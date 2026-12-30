# Edge Climb-Down & Fast Slide-Down Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add `Ctrl` grounded edge mount-down (reverse-mantle with zero forced camera rotation), fix *PEAK*-style mid-air edge catching without compromising pillaring protection, and raise wall climb-down to a *PEAK*-style `3×` fast slide-down (`6.6 m/s`) with smooth slide camera feel.

**Architecture:** All behavioral changes live cleanly inside `ClimbController` (`game/player/climb.gd`), extending its existing physics-driven mantle transition (`_mantle_*` / `step_mantle()`) to support downward lip-to-wall transitions (`_mantle_to_climb`) that hand off into `_enter_climb()` on arrival while preserving moving-raft tracking, busy-hand gating (`is_mantling()`), and `release_climb()` cancellation. `Player` (`game/player/player.gd`) needs no structural changes because `_walk()` already invokes `climb.try_wall()` before jumping and `_physics_process()` already routes `climb.is_mantling()` to `climb.step_mantle()`.

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, Jolt Physics, `dk_voxel`, `CameraFeel`.

**Spec:** [docs/superpowers/specs/2026-12-29-edge-climb-down-design.md](../specs/2026-12-29-edge-climb-down-design.md)

## Global Constraints

- **No tests allowed (`AGENTS.md`):** Do not create, restore, or run tests, and do not add a `tests/` directory. Verify every task via Godot headless parse/class-cache check (`godot --headless --path . --editor --quit`) with zero `SCRIPT ERROR` or `ERROR:` lines, plus targeted code/contract inspection.
- **Zero new input actions:** Do not modify `[input]` in `project.godot`; reuse `dive` (`Ctrl`, currently unused in `WALK`), `jump` (`Space`), and `move_*` (`WASD`).
- **Synthetic `intent` support:** Derive `_drop_just` and `_drop_armed` solely from `intent.dive` inside `ClimbController.begin_frame()`; never query `Input` directly inside `ClimbController`.
- **No forced camera rotation:** Edge mount-down must never modify `player.rotation.y` or `player._look_pitch`; only subtle non-destructive `CameraFeel` offsets are allowed.
- **Preserve external contracts:** Keep `Player.state` (`WALK, SWIM, CLIMB, DEAD`), `Player.intent`, `Player.floor_contact()`, `Player.release_climb()`, `ClimbController.is_mantling()`, and `CameraFeel` cleanup on `release()` / `reset_on_death()`.
- **Wall-fixed lateral tangents:** Keep `_wall_right()` camera-independent (`wall_up.cross(n)`) so turning the camera never causes wall-yaw drift.

## Review Focus

1. **Holding `Ctrl` across mount-down immediately dropping off the wall:** `_drop_armed` must be set to `false` when starting/finishing edge mount-down and stay `false` until `intent.dive` is `false` for at least one physics frame, and `step_climb()` must gate drop on `_drop_just and _drop_armed` (owned by Task 1).
2. **Jump-and-spray pillaring hijack:** Floor jumps while looking steeply down (`look_pitch <= -0.85`), holding `siphon`/`spray`, or rising upward mid-air (`velocity.y > 0.5`) while looking steeply down must never latch (owned by Task 2).
3. **Vanishing wall or bobbing `RigidBody3D` raft during reverse-mantle:** `_mantle_wall_hit` must track local-space position/normal on moving `RigidBody3D` colliders during the arc and abort cleanly to `WALK` (zero velocity, `peak_y` reset, no null errors) if the collider is freed or the arc gets blocked (owned by Task 1).
4. **Shallow curb or blocked-corridor `Ctrl` press:** Pressing `Ctrl` near a step `<= 1.0 m` deep, a walkable slope without a climbable drop-face below, or a wall spot lacking capsule/corridor clearance must do nothing (owned by Task 1).
5. **Fast slide-down exit & camera jitter:** Sliding down at `6.6 m/s` must suppress frantic `climb_bob` oscillation, clamp residual downward velocity on walkable floor release (avoiding unintended Rubber bounce or stale `peak_y`), and clear `&"climb_slide"` on `release()` and `reset_on_death()` (owned by Task 2).

---

### Task 1: `Ctrl` Edge Mount-Down & Reverse-Mantle Transition

**Files:**
- Modify: `game/player/climb.gd:1-295, 515-580, 920-1088`

**Interfaces:**
- Consumes:
  - `Player` (`global_position`, `global_basis`, `velocity`, `state`, `peak_y`, `floor_max_angle`, `city`, `is_on_floor()`, `move_and_slide()`).
  - Existing `ClimbController` helpers: `_cast()`, `_line_check()`, `_forward_flat()`, `_floor_cos()`, `_target_standoff()`, `_enter_climb()`, `_mantle_position()`, `_feel()`, `_sync_shudder()`.
- Produces (internal to `ClimbController`, preserving public API):
  - `_drop_armed: bool` edge-consumption guard (reset in `begin_frame()` when `not dive_now`, consumed on edge mount-down, checked in `step_climb()`).
  - `_try_edge_descend(intent: Dictionary) -> bool` invoked from `try_wall()` when grounded and `_drop_just`.
  - `_begin_descend(cand: Dictionary) -> bool` setting `_mantle_active = true`, `_mantle_to_climb = true`, `_mantle_wall_hit`, and local-space raft offsets.
  - Extended `step_mantle(dt: float, intent: Dictionary) -> void` that tracks moving raft wall hits and hands off to `_enter_climb()` on arrival (or aborts safely to `WALK`).

- [ ] **Step 1: Add edge mount-down constants, `_drop_armed` guard, and reverse-mantle state in `game/player/climb.gd`**

Add constants alongside the mantle constants:
- `DESCEND_LOOKS: Array[float] = [0.55, 0.85, 1.15]`
- `DESCEND_DROP_MIN := 1.0`
- `DESCEND_WALL_DEPTHS: Array[float] = [0.55, 0.95, 1.35]`
- `DESCEND_WALL_RADII: Array[float] = [0.0, 0.10, 0.20]`
- `DESCEND_RISE_FRAC := 0.40`
- `DESCEND_DURATION := 0.28`

Add state fields:
- `_drop_armed := true`
- `_mantle_to_climb := false`
- `_mantle_wall_hit := {}`
- `_mantle_wall_local_pos := Vector3.ZERO`
- `_mantle_wall_local_normal := Vector3.ZERO`

Update lifecycle hooks:
- In `begin_frame()`: if `not dive_now`, set `_drop_armed = true`.
- In `release()` and `reset_on_death()`: reset `_mantle_to_climb = false` and `_mantle_wall_hit = {}`.
- In `step_climb()`: change `if _drop_just:` to `if _drop_just and _drop_armed:`.

- [ ] **Step 2: Implement `_try_edge_descend(intent: Dictionary) -> bool` and `_begin_descend(cand: Dictionary) -> bool` in `game/player/climb.gd`**

Wire into `try_wall(intent, look_pitch, from_water)`:
- After the `_player == null / _relatch_cd / city == null`, `siphon`/`spray`, and `grip <= MIN_LATCH_GRIP` checks—and **before** the `look_pitch <= MAX_LATCH_DOWN_PITCH` gate—if `not from_water and _player.is_on_floor() and _drop_just and _drop_armed`:
  - Call `if _try_edge_descend(intent): _jump_buffer = 0.0; return true`.

Implement `_try_edge_descend(intent: Dictionary) -> bool`:
- Choose horizontal probe direction `dir`: if `move.length() > 0.2`, use normalized horizontal `_player.global_basis * Vector3(move.x, 0.0, move.y)`; otherwise use `_forward_flat()`.
- For each `ahead: float in DESCEND_LOOKS`:
  1. Check step-out clearance from `from + Vector3.UP * 0.9` to `from + Vector3.UP * 0.9 + dir * ahead` (and head height `+1.55`) with `_line_check(..., 0.18)`; if blocked, stop scanning further `ahead` distances.
  2. Cast downward from `from + dir * ahead + Vector3.UP * 0.35` down `DESCEND_DROP_MIN + 1.4` m. If it hits a walkable floor (`normal.y >= _floor_cos()`) within `DESCEND_DROP_MIN` below `from.y`, continue to the next `ahead` distance (not yet past the lip).
  3. Once past a real drop-off, probe inward (`-dir`) for the wall face at each `depth: float in DESCEND_WALL_DEPTHS`:
     - `probe_from = from + dir * ahead - Vector3.UP * depth`
     - `probe_to = probe_from - dir * (ahead + 0.55)`
     - Progressive spherecast over `DESCEND_WALL_RADII`.
     - Accept the first hit with `hit.normal.y < _floor_cos()` and `hit.normal.y >= OVERHANG_MIN_Y`.
  4. Compute target body feet `target_feet = hit.position + hit.normal * _target_standoff(hit.normal) - Vector3.UP * CHEST`.
  5. Validate via `_validate_descend(from, dir, ahead, target_feet, hit)`:
     - Check capsule clearance at `target_feet + Vector3.UP * (CAPSULE_HEIGHT * 0.5)` using `_clearance_q` (`intersect_shape(..., 1).is_empty()`).
     - Compute `apex = Vector3(target_feet.x, maxf(from.y + 0.04, target_feet.y + 0.25), target_feet.z)`.
     - Confirm corridor clearance (`_line_check(..., 0.18).is_empty()`) from `from + Vector3.UP * 1.1` → `apex + Vector3.UP * 1.1` and `apex + Vector3.UP * 1.0` → `target_feet + Vector3.UP * 1.0`.
     - Return `{"end": target_feet, "apex": apex, "hit": hit}` if valid.
  6. On first valid candidate, return `_begin_descend(cand)`.

Implement `_begin_descend(cand: Dictionary) -> bool`:
- Set `_mantle_active = true`, `_mantle_to_climb = true`, `_mantle_start = _player.global_position`, `_mantle_apex = cand.apex`, `_mantle_end = cand.end`, `_mantle_rise_frac = DESCEND_RISE_FRAC`, `_mantle_duration = DESCEND_DURATION`, `_mantle_t = 0.0`, `_mantle_stuck_t = 0.0`.
- Store `_mantle_wall_hit = cand.hit`, `_mantle_collider = cand.hit.get("collider")`, `_mantle_point = cand.end`.
- If `_mantle_collider` is a valid `RigidBody3D`, store `_mantle_end_local`, `_mantle_wall_local_pos = body.to_local(hit.position)`, and `_mantle_wall_local_normal = (body.global_basis.inverse() * hit.normal).normalized()`.
- Consume `_drop_armed = false` and `_jump_armed = false`.
- Reset climb velocities/timers and apply subtle vertical dip on `&"climb_mantle"` (`Vector3(0.0, -0.05, 0.0)`), without touching `_player.rotation` or `_player._look_pitch`.
- Set `_player.state = Player.WALK`, `_player.velocity = Vector3.ZERO`, `_player.peak_y = _player.global_position.y`. Return `true`.

- [ ] **Step 3: Extend `step_mantle()` to track moving wall hits and hand off into `_enter_climb()`**

In `step_mantle(dt, intent)`:
- Inside the `RigidBody3D` carry block: when `_mantle_to_climb` is true, also refresh `_mantle_wall_hit["position"] = body.to_global(_mantle_wall_local_pos)` and `_mantle_wall_hit["normal"] = (body.global_basis * _mantle_wall_local_normal).normalized()`.
- If `_mantle_to_climb` is true and `_mantle_collider != null` became freed (`not is_instance_valid(_mantle_collider)`), abort cleanly to `WALK` (clear `_mantle_active`, `_mantle_to_climb`, `_mantle_wall_hit`, `climb_mantle`, zero velocity, reset `peak_y`).
- On stuck abort (`_mantle_stuck_t >= MANTLE_STUCK_LIMIT`): also clear `_mantle_to_climb = false` and `_mantle_wall_hit = {}`.
- On completion (`_mantle_t >= 1.0`):
  - If `_mantle_to_climb`:
    - Save `hit := _mantle_wall_hit`, clear `_mantle_active = false`, `_mantle_to_climb = false`, `_mantle_collider = null`, `_mantle_wall_hit = {}`, clear `&"climb_mantle"`.
    - Confirm `var col: Object = hit.get("collider")` is valid; if valid, call `_enter_climb(hit, false, 0.0)` and keep `_drop_armed = false` (if `intent.get("dive", false)` is still held). Otherwise fall back cleanly to `WALK` with `velocity = Vector3.ZERO` and `peak_y = _player.global_position.y`.
    - Return without applying upward-mantle `MANTLE_CARRY_SPEED`.

- [ ] **Step 4: Verify Godot parse and review edge-case invariants**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Expected: `PARSE_OK`.
Double-check in `game/player/climb.gd`:
- Zero references to `_player.rotation` or `_look_pitch` mutation.
- Zero calls to `Input.*`.
- `_drop_armed` is consumed on `_begin_descend()` and checked in `step_climb()`.

- [ ] **Step 5: Commit**

```bash
git add game/player/climb.gd
git commit -m "feat(climb): add Ctrl grounded edge mount-down reverse-mantle"
```

---

### Task 2: Fixed *PEAK*-Style Airborne Catch & `3×` Fast Slide-Down

**Files:**
- Modify: `game/player/climb.gd:1-125, 165-450, 500-520, 830-865`

**Interfaces:**
- Consumes:
  - `CameraFeel.set_channel(&"climb_slide", ...)`, `CameraFeel.clear_channel(&"climb_slide")`, `CameraFeel.set_shudder(&"climb_shudder", ...)`.
- Produces (internal to `ClimbController`, preserving public API):
  - `CLIMB_DOWN_SPEED := 6.6` (`3.0 × CLIMB_SPEED`).
  - `_probe_grab(fwd: Vector3, allow_down_air := false) -> Dictionary`.
  - `_slide_down_feel: float` driving `&"climb_slide"` FOV/settle and mild slide rumble while suppressing hand-over-hand `&"climb_bob"`.

- [ ] **Step 1: Relax airborne edge-catch rules in `try_wall()` and `_probe_grab()`**

Add constants in `game/player/climb.gd`:
- `AIR_LATCH_DOWN_PITCH := -1.35`
- `AIR_EYE_MIN_Y := -0.95`
- `AIR_DOWN_MAX_VY := 0.5`

Update `try_wall(intent, look_pitch, from_water)`:
- Compute `var on_floor := not from_water and _player.is_on_floor()` and `var allow_down_air := not on_floor and _player.velocity.y <= AIR_DOWN_MAX_VY`.
- Replace `if look_pitch <= MAX_LATCH_DOWN_PITCH or grip <= MIN_LATCH_GRIP:` with:
  - `grip <= MIN_LATCH_GRIP` checked early (before `_try_edge_descend`).
  - `var min_pitch := AIR_LATCH_DOWN_PITCH if allow_down_air else MAX_LATCH_DOWN_PITCH`
  - `if look_pitch <= min_pitch: return false`
- In the `else` (airborne) branch: remove `if m.y > 0.35: return false` so backing off a ledge and pressing/holding `Space` catches the wall.
- Pass `allow_down_air` into `_probe_grab(fwd, allow_down_air)`.

Update `_probe_grab(fwd: Vector3, allow_down_air := false) -> Dictionary`:
- Add a small helper `_probe_eye_grab(min_eye_y: float, wall_only: bool) -> Dictionary` casting along camera look ray (`REACH_EYE`) over `GRAB_RADII` (rejecting walkable hits `hit.normal.y >= _floor_cos()` when `wall_only` is true).
- When `allow_down_air` and camera `eye_dir.y < -0.35`: try `_probe_eye_grab(AIR_EYE_MIN_Y, true)` **first** so looking down at a steep face below a lip grabs it cleanly, then fall back to chest and knee probes.
- Otherwise keep the existing chest → knee → eye (`min_eye_y = -0.65`, `wall_only = false`) order.

- [ ] **Step 2: Implement *PEAK*-style `3×` fast slide-down (`6.6 m/s`), safe floor exit, and slide camera feel**

Update constants & state in `game/player/climb.gd`:
- Raise `CLIMB_DOWN_SPEED := 6.6` (`3.0 × CLIMB_SPEED`).
- Add `SLIDE_DOWN_FOV := 2.0` and `SLIDE_DOWN_MIN_SPEED := 2.8`.
- Add `var _slide_down_feel := 0.0`.
- Clear `_slide_down_feel = 0.0` in `release()`, `reset_on_death()`, `_enter_climb()`, and `_begin_mantle()` / `_begin_descend()`.
- Clear `&"climb_slide"` in `_clear_feel()`.

Update `step_climb()` and `_sync_shudder()`:
- Compute `var down_speed := maxf(-_tangent_vel.dot(wall_up), 0.0)` and `var fast_sliding := m.y > 0.25 and not lunge_active and down_speed >= SLIDE_DOWN_MIN_SPEED`.
- Smoothly chase `_slide_down_feel` toward `clampf((down_speed - SLIDE_DOWN_MIN_SPEED) / maxf(CLIMB_DOWN_SPEED - SLIDE_DOWN_MIN_SPEED, 0.1), 0.0, 1.0)` when `fast_sliding`, else toward `0.0` (rate `10.0 * dt`).
- In the `feel != null` block:
  - If `_slide_down_feel > 0.02`: clear `&"climb_bob"` and set `feel.set_channel(&"climb_slide", Vector3(0.0, -0.025 * _slide_down_feel, 0.0), Vector3.ZERO, SLIDE_DOWN_FOV * _slide_down_feel)`.
  - Else: clear `&"climb_slide"` and run the existing `climb_bob` when `moving`.
- In `_sync_shudder()`:
  - Keep full `1.0` shudder when `_slip_burst > 0.0 or in_clutch() or _fail_shudder > 0.0`.
  - Else if `is_climbing() and _slide_down_feel > 0.05`: call `feel.set_shudder(&"climb_shudder", 0.35 * _slide_down_feel, 0.25)`.
  - Else clear `&"climb_shudder"`.
- On walkable floor release while pushing/sliding down (both in the `kind == "walkable"` branch when `pushing_down` and the `_player.is_on_floor()` exit at the bottom of `step_climb()`): after `release(0.15)`, clamp `_player.velocity.y = maxf(_player.velocity.y, -0.5)` so exiting a `6.6 m/s` slide onto any floor (including `Mat.RUBBER`) settles cleanly with zero unintended bounce.

- [ ] **Step 3: Verify Godot parse cleanly**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Expected: `PARSE_OK`.

- [ ] **Step 4: Commit**

```bash
git add game/player/climb.gd
git commit -m "feat(climb): relax airborne edge catch and add PEAK-style 3x fast slide-down"
```

---

### Task 3: Sync Design Docs (`GDD` & `Balancing & Pacing`)

**Files:**
- Modify: `docs/design-docs/flooded_city_tower_gdd.md:48-52, 95-100`
- Modify: `docs/design-docs/balancing-and-pacing.md:36-43`

**Interfaces:**
- Consumes: Final control & speed values from `game/player/climb.gd` (`Ctrl` grounded edge mount-down, `S` `6.6 m/s` fast slide-down).
- Produces: Synchronized player-facing design documentation.

- [ ] **Step 1: Update movement and control summaries in `docs/design-docs/flooded_city_tower_gdd.md`**

- In §3.1 (`Movement & Vertical Routes`): add `Ctrl` while grounded near a drop-off to mount down over a lip into `CLIMB`, and note `S` fast slide-down (`6.6 m/s`) while climbing.
- In §3.4 (`Cohesive Zero-Mode Controls`): update the Movement bullet to include `Ctrl` at a ledge to mount down (and drop off a wall) and `S` fast slide-down on walls.

- [ ] **Step 2: Update climbing table row in `docs/design-docs/balancing-and-pacing.md`**

- In §2.1 (`Player Movement`): change `2.6 m/s down` to `6.6 m/s fast slide-down` and mention `Ctrl` grounded edge mount-down alongside sticky cling.

- [ ] **Step 3: Verify diff and commit**

Run: `git diff docs/design-docs/`
Expected: Only the targeted movement/control lines in the two docs changed.

```bash
git add docs/design-docs/flooded_city_tower_gdd.md docs/design-docs/balancing-and-pacing.md
git commit -m "docs: document Ctrl edge mount-down and 3x fast slide-down"
```
