# Edge Climb-Down Design

Date: 2026-12-29. Project: **Flooded City Tower** (Godot 4.8, Forward Plus, Jolt Physics). Size: **Small change** (focused extension to `ClimbController` in `game/player/climb.gd` + GDD/balancing doc sync).

---

## 1. Intent & Why

Currently, players standing atop a high roof, bridge, or floating island have **no reliable way to climb down** onto the cliff face below:
- [climb.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/player/climb.gd) blocks downward-looking grabs (`MAX_LATCH_DOWN_PITCH = -0.85`, `eye_dir.y > -0.65`), requires `W + Space` to latch from the floor, and rejects mid-air grabs while holding `S` (`move.y > 0.35`).
- Unlike *PEAK* (whose `CharacterClimbing.TryToStartWallClimb` uses a dedicated empty-handed LMB climb input to grab straight along the 3D look ray without colliding with jumping), our LMB/RMB are permanently Siphon/Spray and `Space` doubles as Jump and Climb-Latch.

Success: a player standing near any real drop-off can deliberately mount down onto the wall face below with `Ctrl`—without fighting `Space` or risking an accidental leap—and stepping/backing off a ledge and pressing `Space` in mid-air also catches the face reliably, while jump-and-spray pillaring stays 100% protected.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **`Ctrl` (`dive`) edge mount-down while grounded:** Pressing `Ctrl` near a drop-off runs a short, physics-integrated reverse-mantle over the lip and latches directly onto the climbable face below (including slight overhangs and bobbing `RigidBody3D` rafts).
- **Fixed *PEAK*-style mid-air edge catch:** Walking or backing off an edge and pressing `Space` in mid-air reliably catches a wall—even when holding `S` or looking downward at the face—whenever not spraying/siphoning or rising upward.
- ***PEAK*-style fast slide-down (`S` while climbing):** Holding `S` on a wall accelerates into a fast controlled slide-down at `3×` climb speed (`~6.6 m/s`, matching *PEAK*'s `wallUp * -3.0` descent in `CharacterClimbing.GetRequestedPostition`), with smooth slide camera feel instead of frantic step-bobbing.
- **No forced camera rotation (User-Decided):** Mounting down over an edge leaves the player's camera yaw and pitch untouched; the player turns with the mouse whenever they want.
- **Aligned design docs:** Sync `Ctrl` edge mount-down and fast slide-down in `docs/design-docs/flooded_city_tower_gdd.md` and `docs/design-docs/balancing-and-pacing.md`.

### Non-Goals
- No extended horizontal spraying ("sneak-and-build") changes (tabled for a separate design).
- No new input actions in `project.godot` (reuses `dive` / `Ctrl`, currently unused in `WALK`).
- No changes to directional lunge rules, grip refill, or HUD/Crosshair layout *(agent call — keep scope tight)*.
- No tests (per `AGENTS.md`, no tests are allowed in this repository).

### Anti-Goals
- **Accidental wall-drop on arrival:** Holding `Ctrl` across the edge mount-down must never fire `CLIMB`'s clean drop on the frame the player latches.
- **Pillaring hijacks:** Jumping upward while looking steeply down or spraying/siphoning next to a wall must never accidentally latch.
- **Shallow-curb triggers:** Pressing `Ctrl` near a small step (`<= ~1.0 m` drop) or where no climbable face / body clearance exists must cleanly do nothing.
- **Camera-yaw wall drift:** Keeping the player's back to the wall after mounting down must not invert or break existing camera-independent wall tangents (`wall_up`, `wall_right`) or pull the player off the wall *(agent call)*.

---

## 3. Constraints

- **Existing contracts:** Preserve `Player.state` (`WALK, SWIM, CLIMB, DEAD`), `Player.intent` (`move`, `jump`, `sprint`, `dive`, `siphon`, `spray`), `Player.release_climb()` (must cancel an in-progress edge mount-down cleanly just like mantling), `ClimbController.is_mantling()` (or unified transition check so `Player._physics_process` suppresses sprayer hands and resets `peak_y`), and `RigidBody3D` raft carry.
- **Synthetic `intent` compatibility:** Edge triggers (`_drop_just`, `_drop_armed`) must derive from `intent.dive` inside `ClimbController.begin_frame()`, never raw `Input`.
- **Player capsule & slopes:** `CAPSULE_RADIUS = 0.35 m`, `CAPSULE_HEIGHT = 1.8 m`, `CHEST = 1.0 m`, `floor_max_angle ≈ 50°`, `OVERHANG_MIN_Y = -0.70`.

---

## 4. Approaches Considered

1. **Approach A — `Ctrl` Edge Mount-Down + Fixed Mid-Air Catch *(Chosen)*:**
   - Reuse unused ground `Ctrl` (`dive`) to run a short reverse-mantle over a lip directly into `CLIMB`, paired with relaxing airborne `Space` catch (`m.y > 0.35` and downward look when falling & not spraying/siphoning).
   - *Trade-off:* Adds a small reverse-mantle transition in `ClimbController`, but completely avoids `Space` jump-vs-climb ambiguity, keeps pillaring 100% safe, and handles sharp 90° voxel roof lips cleanly from first-person eye height.
2. **Approach B — Pure *PEAK*-Style Look-Down Grab (No Edge Transition):**
   - Remove downward pitch/eye-ray limits so standing at a lip lets you raycast straight down at the cliff face and pull onto it.
   - *Trade-off:* Simplest code, but collides badly with `Space` being Jump (missing reach by 10 cm jumps you off the roof), and a sharp 90° voxel lip is hard to aim underneath from `1.65 m` eye height.
3. **Approach C — Auto-Grab When Backing Off a Ledge (*BotW*-Style):**
   - Automatically flip onto the wall whenever walking backward (`S`) off a drop.
   - *Trade-off:* Zero extra button presses, but walking backward blindly toward drops feels awkward in first person and interferes with intentional drop-offs into water or weather dodges.

---

## 5. Decided Behavior & Design Details

### 5.1 `Ctrl` Edge Mount-Down (`game/player/climb.gd`)
- **Preconditions:** Grounded (`state == WALK and is_on_floor()`), `_drop_just` (`Ctrl` edge-triggered), `_relatch_cd <= 0`, `grip > MIN_LATCH_GRIP`, not holding `siphon` or `spray`, and not already mantling/descending.
- **Probe direction *(agent call)*:** Horizontal wish direction when `move.length() > 0.2`, otherwise camera flat forward (`_forward_flat()`). This lets you mount down in the direction you're walking or facing—including backing up to an edge while pressing `S + Ctrl`.
- **Drop-off & wall-face discovery:**
  1. Probe horizontally out past the lip at short offsets (`~0.55 m, 0.85 m, 1.15 m`) from hip/chest height, confirming the step-out path above the lip is unobstructed.
  2. Cast downward from past the lip; require a real drop (no walkable floor within `~1.0 m` below feet).
  3. From below the lip (`feet.y - 0.55 m`, `-0.95 m`, `-1.35 m`), cast inward (`-dir`) with progressive spherecast radii (`0.0, 0.10, 0.20`) to find a climbable face (`normal.y < floor_cos` and `normal.y >= OVERHANG_MIN_Y`).
  4. Validate capsule clearance at the target climb body position (`hit.position + hit.normal * _target_standoff(hit.normal) - Vector3.UP * CHEST`) and clear corridor from current position over the lip to the wall spot.
- **Reverse-mantle transition (~`0.26–0.30 s`):**
  - Reuses the existing physics-driven two-phase arc (`move_and_slide()` + `RigidBody3D` local-space raft tracking + stuck abort to `WALK`) via a shared/parallel transition state covered by `is_mantling()` (so hands stay busy, `peak_y` stays reset, and `release_climb()` cancels cleanly).
  - Phase 1 (~40%): glide out clear of the lip edge.
  - Phase 2 (~60%): lower smoothly to the wall standoff position.
  - **Camera (User-Decided):** **Zero forced yaw or pitch rotation.** Only a subtle vertical camera-feel dip (`climb_mantle` channel, matching upward mantling).
  - **Arrival:** Calls `_enter_climb(wall_hit, false, 0.0)` and sets `_drop_armed = false` until `intent.dive` returns `false` for at least one physics frame, so holding `Ctrl` across the transition cannot immediately detach you.
- **Wall movement after arrival *(agent call)*:** Keep `wall_right = wall_up.cross(n)` camera-independent (matching the existing climbing anti-goal); `W`/`S` always move up/down the wall regardless of camera yaw, and the player turns with the mouse at their own pace.

### 5.2 Fixed *PEAK*-Style Mid-Air Catch (`game/player/climb.gd`)
- In `try_wall()` when **airborne** (`not on_floor`):
  - Remove the `m.y > 0.35` rejection so backing off a ledge and pressing/holding `Space` catches the wall face.
  - Allow downward-looking grabs (relaxing `MAX_LATCH_DOWN_PITCH` down to `~-1.35 rad` and `_probe_grab`'s eye-ray vertical gate down to `~-0.95`) **only when** `not siphon`, `not spray`, and `_player.velocity.y <= 0.5` (falling/stepping off, never rising on a pillar jump).
  - Keep floor-latch rules unchanged (`on_floor` still requires `W + Space` and `look_pitch > MAX_LATCH_DOWN_PITCH`) so jump-and-spray pillaring from the ground stays 100% protected.
  - Existing fall-catch speed/grip gate (`CATCH_FREE_SPEED = 4.0`, `MAX_CATCH_SPEED = 13.5`) continues to govern high-speed mid-air catches unchanged.

### 5.3 *PEAK*-Style Fast Slide-Down (`game/player/climb.gd`)
- **Speed & control:** Raise `CLIMB_DOWN_SPEED` from `2.6 m/s` to `6.6 m/s` (`3.0 × CLIMB_SPEED`, directly matching *PEAK*'s `wallUp * -3.0` when holding `S` in `CharacterClimbing.GetRequestedPostition`), scaled proportionally by `m.y` so analog/brief taps stay controllable and `CLIMB_ACCEL` (`18.0 m/s²`) gives a ~`0.37 s` smooth ramp-up and brake when releasing `S`.
- **Grip & slickness *(agent call)*:** Keeps standard active-climb grip drain (`CLIMB_DRAIN` × angle/slip multipliers), which matches *PEAK* and naturally makes descending `3×` more grip-efficient per meter (`~60 m` per bar) than climbing up, while still allowing slick/glass surfaces to stack their extra slide velocity cleanly.
- **Safe landing & wall-wrap:** Because `total_step` is subdivided by `SUBSTEP_MAX = 0.18 m`, sliding down at `6.6 m/s` (~`0.11 m/frame` at 60 Hz) still tracks rough voxel faces cleanly and exits safely to `WALK` (with `peak_y` reset, zero fall damage) upon hitting a walkable floor/ledge.
- **Camera feel *(agent call)*:** Suppress the alternating hand-over-hand `climb_bob` while actively sliding down (`m.y > 0.25` and moving downward) so it never oscillates frantically at 12 steps/s; instead apply a subtle downward slide feel (light FOV widen ~`+2.0°` + mild low-amplitude slide rumble on `climb_shudder` or `climb_bob` channel) that fades out smoothly on braking.

### 5.4 Files Touched
- `game/player/climb.gd` — edge mount-down probe, reverse-mantle transition into `_enter_climb()`, `_drop_armed` guard, relaxed airborne catch rules, and `3×` fast slide-down (`CLIMB_DOWN_SPEED = 6.6`) with smooth slide camera feel.
- `game/player/player.gd` — no structural changes needed unless a tiny hook is cleaner (e.g., `try_wall()` already runs in `_walk()` before jump and `is_mantling()` already gates `_physics_process`).
- `docs/design-docs/flooded_city_tower_gdd.md` & `docs/design-docs/balancing-and-pacing.md` — add `Ctrl` edge mount-down and fast `S` slide-down to the movement controls summary.

---

## 6. What's Left to the Builder

- Exact probe offsets, drop depth threshold, and reverse-mantle duration/apex curve tuning on rough carved voxel lips and moving rafts.
- Whether to share `_mantle_*` fields with an explicit target mode (e.g., `_mantle_to_climb: bool` + `_mantle_wall_hit: Dictionary`) or keep dedicated descend state fields inside `ClimbController`.
- Clean re-verification of `_probe_grab()` cast order when airborne and looking steeply down (so looking down at a steep face below your chest grabs it cleanly without hitting flat ground first).
