# Climbing System Rework (BotW + PEAK Feel)

Date: 2026-12-28. Project: **Flooded City Tower** (Godot 4.8, Forward Plus, Jolt Physics).

---

## 1. Intent & Why

The current climbing implementation in `game/player/player.gd` feels stiff, frustrating, and disconnected from the rest of the controller:
- Moving on a wall pushes straight along `Vector3.UP` instead of the wall's surface tangent, snagging or detaching on uneven voxel faces and slopes.
- Players cannot climb downward (`S` is clamped out), and `A`/`D` move along camera yaw rather than the wall, so turning the camera drags the player off or into the wall.
- Entry requires holding `Space` continuously while pushing `W` (competing with jumping and cramping the hand), letting go drops flatly with no kick-off or lunge, and `_try_mantle()` only fires once all wall rays miss—then runs a robotic two-step linear tween.
- Slick surfaces (`Surface.is_slick()`) silently hard-reject or instantaneously drop the player with no tactile warning, and there is zero camera, grip, or HUD feedback.

**Role in the game:** Climbing is a **tactile, smooth supporting movement addon** for scaling complex, irregular voxel terrain and scrambling out of water onto rafts/ledges. Because players can already jump-and-spray downward (Minecraft-style pillaring), build stairs/shelves, and chain elemental launches, spraying and building remain the core vertical mechanics—climbing should feel effortless and physical without becoming heavy survival micromanagement or interfering with pillaring.

**Inspiration synthesis:**
- From ***Breath of the Wild***: smooth surface-conforming 4-way movement across irregular terrain and corners, zero grip drain while hanging still to read the route, rhythmic slipping on wet/slick faces, crisp ledge mantling, and a minimal contextual radial grip arc that disappears when you're not climbing.
- From ***PEAK***: first-person physical commitment, energetic directional wall lunges (`Shift`) that spend a chunk of grip, and the high-drama split-second **clutch lunge** window right as grip hits zero.

Success: climbing across carved voxel ruins, curved cliffs, and bobbing rafts feels fluid, expressive, and legible in first person, never accidentally hijacks jump-and-spray pillaring, and naturally invites hybrid play (climbing a tricky face, lunging for a lip, or kicking off to spray a catch-ledge mid-air).

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Dedicated `ClimbController` component (`game/player/climb.gd`):** Cleanly separated child node on `Player` (matching `Exposure` and `ChemBody`) handling probing, surface-tangent climbing, sticky cling, lunges, clutch saves, kick-off jumps, velocity-driven mantling, continuous surface slip, and camera feel.
- **Smooth voxel-friendly surface traversal:** Multi-ray probing with smoothed averaged normals, wall-tangent 4-way movement (including down), outer corner wrapping, overhang ceilings, walkable-slope exit, and moving `RigidBody3D` raft carry.
- **Sticky cling controls with pillar protection:** Press `Space` while pushing into a wall to latch (hands-free thereafter); `WASD` climbs 4-way; `Shift` lunges directionally; `Space` kicks off away from the wall; `Ctrl` (`dive`) drops cleanly. Latch is suppressed when looking steeply down or actively spraying/siphoning.
- **Light contextual grip + clutch lunge:** Generous grip pool (`0..1`), zero idle drain on dry walls, burst cost on lunges, `0.35 s` clutch-lunge grace window at zero grip, fast refill on walkable ground or in water (no refill in mid-air).
- **Continuous slickness (nothing hard-rejects):** Wet, frosted, oiled, ice, and glass faces all permit brief emergency clinging while sliding downward and burning grip faster (rhythmic slips on wet/frosted/oiled; continuous fast slide + heavy grip burn on ice/glass).
- **Physics-integrated smooth mantle:** Replaces the robotic two-stage tween with a continuous curved vault that triggers proactively at lips (including mid-lunge) and carries gently into walking momentum.
- **First-person camera feel + contextual crosshair grip arc:** Subtle hand-over-hand bob/roll, latch dip, lunge FOV/lift, slip shudder, and a `UiTheme`-styled radial grip arc hugging `Crosshair` that stays invisible off walls.
- **Aligned design docs:** Update climbing rules in `docs/design-docs/flooded_city_tower_gdd.md` and `docs/design-docs/balancing-and-pacing.md`.

### Non-Goals
- **No permanent stamina bar on the HUD** and no coupling of climb grip to Injury/Frost/Scorch on `HealthBar`.
- **No 3D arms / first-person viewmodel** or procedural audio system additions.
- **No new input actions in `project.godot`** (reuses `move_*`, `jump`, `sprint`, `dive`, `siphon`, `spray`).
- **No climbing relics** or changes to Siphon-Sprayer building/pillaring rules.
- **No tests:** Per `AGENTS.md`, no tests are allowed in this repository; do not create, restore, or run tests or add a `tests/` directory.

### Anti-Goals (Failure Modes to Prevent)
- **Pillaring hijacks:** Jumping while looking downward or spraying/siphoning next to a wall must never accidentally latch onto the wall.
- **Immediate accidental kick-off:** Holding `Space` slightly past the frame that latches onto a wall must never trigger kick-off on the next frame.
- **Camera-yaw wall drift:** Turning the camera while clinging or climbing must never change your wall-tangent `WASD` travel direction or pull you off the wall.
- **Invisible hard-reject walls:** No surface material or wetness/frost/oil state silently rejects latch with zero feedback; slickness is always communicated physically via sliding and grip drain.
- **Breaking existing contracts:** Preserve `Player.state` enum (`WALK, SWIM, CLIMB, DEAD`), `Player.intent` dictionary compatibility, `Player.floor_contact()`, `Player.release_climb()` (called by `Blast`, `Geyser`, `StormDebris`), and `$Camera`'s node path, base eye height (`1.65 m`), and pitch control (`look_at_point`, `_unhandled_input`, `_swim`).

---

## 3. Constraints Found in the Codebase

- **Engine & Physics:** Godot `4.8` (`Forward Plus`), `Jolt Physics`, `dk_voxel` static terrain + `RigidBody3D` buoyant fragments (`VoxelFragment`). Player is a `CharacterBody3D` (`CapsuleShape3D` radius `0.35 m`, height `1.8 m`, `floor_max_angle = 0.872665 rad` ≈ `50°`, `floor_snap_length = 0.35 m`).
- **External Callers of Climbing:**
  - `game/behaviours/blast.gd:70`, `game/behaviours/geyser.gd:78`, and `game/run/storm_debris.gd:206` call `player.release_climb()` immediately before applying launch velocity. `release_climb()` must cleanly cancel both active `CLIMB` and active `MANTLE` and apply a short relatch cooldown.
  - `game/world/surface.gd:64` (`Surface.is_slick`) is currently only called from `game/player/player.gd`.
- **Camera Ownership & Readers:**
  - `game/player/player.gd` reads `camera.position.y` in `_swim()` (`city.flood.level - (camera.position.y - 0.35) - global_position.y`) and sets `camera.rotation.x` in `_unhandled_input()` and `look_at_point()`.
  - `SiphonSprayer`, `VoxelFlames`, `Creative`, and air/recoil relics read `player.camera.global_position` and `player.camera.global_basis`.
  - Therefore, camera feel offsets must be applied non-destructively on top of a stored base pitch (`_look_pitch`) and base eye height (`EYE_HEIGHT = 1.65`) and base FOV (`BASE_FOV = 80.0`), never accumulating drift across frames and always using `EYE_HEIGHT` (not the bobbed `camera.position.y`) in `_swim()`.
- **UI System:** `game/ui/system/` uses zero autoloads (`UiTheme`, `UiSpring`, `UiTransitions`). `game/ui/crosshair.gd` is a full-screen `Control` centered at `size * 0.5`. `game/ui/hud.gd` already holds `@export var player: Player`.
- **Synthetic `intent` Support:** `Player` drives movement from `intent: Dictionary` so non-local callers can drive it without raw `Input`. Edge-triggered actions (`jump_just_pressed`, `lunge_just_pressed`, `drop_just_pressed`) must be derived by comparing current `intent` booleans against previous-frame booleans inside the physics step rather than querying `Input.is_action_just_pressed()` directly.

---

## 4. Approaches Considered

1. **Approach 1 — Dedicated `ClimbController` + Multi-Probe Surface Solver & Velocity-Driven Mantle *(Chosen)*:**
   - Extract all climbing, mantling, grip/clutch, surface-slip, and camera-feel logic into `game/player/climb.gd` attached to `Player`.
   - Use a multi-ray probe fan + corner-wrap probe to compute smoothed surface normals and camera-independent wall-tangent movement; replace the two-stage mantle tween with a continuous physics-integrated vault; replace binary `Surface.is_slick()` with continuous `Surface.slip_factor()`.
   - *Why chosen:* Carved voxel terrain is bumpy and irregular; multi-point normal smoothing and corner wrapping eliminate snagging and jitter, velocity-driven mantling handles bobbing rafts and mid-lunge lips cleanly, and isolating climbing in `ClimbController` keeps `player.gd` concise and matches `Exposure`/`ChemBody`.
2. **Approach 2 — Lightweight Inline Rework in `player.gd` (Single-Normal Solver):**
   - Keep all logic inside `player.gd`, upgrading the existing 4-height ray check to wall-tangent math and keeping an eased mantle tween.
   - *Why rejected:* Bloats `player.gd` past ~700 lines, jitters/snags more on rough carved voxel geometry and sharp outer corners, and keeps stiffer tweened mantling on moving rafts.
3. **Approach 3 — Physics-Tethered Virtual Handholds:**
   - Cast alternating left/right anchor points on the wall and pull `CharacterBody3D` via damped springs between anchors.
   - *Why rejected:* High instability risk on moving buoyant rafts and destructible voxel surfaces, and tends to feel floaty in first person without visible 3D arms showing hand placement.

---

## 5. Design Specification

### 5.1 Controls & State Transitions (User-Decided Sticky Cling)

| Action | Input (`intent` key) | Trigger & Behavior |
|---|---|---|
| **Latch / Mantle** | `Space` (`jump`) + pushing forward (`move.y < -0.35`) | From `WALK` or `SWIM`: allowed only when `_relatch_cd <= 0`, not holding `siphon` or `spray`, camera pitch `> -0.85 rad` (~`-49°`, prevents pillaring hijack), and `grip > 0.05`. Tries smooth **Mantle** first (if a walkable lip `<= 1.6 m` above feet exists), otherwise enters `CLIMB` (subject to the mid-air fall-catch speed gate below). On the floor, pressing `Space` while flush against a climbable wall latches immediately; if not yet flush, normal jump executes and continuing to hold `Space` + `W` mid-air latches as soon as the body reaches the wall. |
| **4-Way Climb** | `W`/`A`/`S`/`D` (`move`) | Hands-free while in `CLIMB` (no need to hold `Space`). Moves along smoothed wall tangents (`wall_up`, `wall_right`), independent of camera yaw. |
| **Directional Lunge** | `Shift` (`sprint`, edge-triggered) | *PEAK*-style burst along the wall tangent in the held `WASD` direction (up if neutral; `S`-only clamps upward so you don't lunge into your feet). Spends `0.25` grip. Vertical component is dampened on `GLASS`/`ICE` (`§5.4`). Also works once during the `0.35 s` **clutch window** at `0` grip. |
| **Wall Kick-Off** | `Space` (`jump`, edge-triggered *after* latch press is released) | Launches up and away from the wall (`wall_normal * 6.5 + Vector3.UP * 8.0`, gently steered by horizontal `WASD` or camera look when facing away from the wall). Costs `0.15` grip *(agent call — prevents infinite zero-cost wall-jump climbing)*, while still allowing a final `0`-grip escape kick-off during the clutch window (leaving `grip = 0` so no mid-air re-latch is possible until grounded). Sets `_relatch_cd = 0.25 s`, resets `peak_y`, immediately frees sprayer hands. |
| **Clean Drop** | `Ctrl` (`dive`, edge-triggered) | Detaches straight down with a tiny outward nudge (`wall_normal * 0.6`), sets `_relatch_cd = 0.25 s`, resets `peak_y`. |

**Mid-air fall-catch gate (User-Decided):** Catching a wall while falling downward (`velocity.y < -4.0 m/s`) is speed-capped and costs grip:
- If falling faster than `MAX_CATCH_SPEED = 13.5 m/s` (≈ `~3.8 m` pure freefall at `GRAVITY = 24`), hands rip past the wall: latch fails with a brief downward camera shudder and `_relatch_cd = 0.20 s`, so terminal/lethal falls cannot be canceled for free on a wall.
- Between `4.0 m/s` and `13.5 m/s` downward speed, catching deducts a linear impact grip cost up to `0.35` (`lerpf(0.0, 0.35, (fall_speed - 4.0) / 9.5)`). If remaining `grip` drops to `0.0` on impact, the climber enters the clutch window cleanly; if `grip` is already `<= 0.05`, the catch fails with a slip shudder.

**Latch-press consumption rule:** When `Space` triggers entry into `CLIMB`, `ClimbController` sets `_jump_armed = false` until `intent.jump` becomes `false` for at least one physics frame. This guarantees holding `Space` across the latch frame never fires Kick-Off accidentally.

**Hands-busy rule:** While `player.state == Player.CLIMB` or `climb.is_mantling()`, `sprayer.step(...)` receives `false, false` (both hands are on the wall), matching existing `player.gd` behavior.

---

### 5.2 Multi-Probe Surface Solver & Corner Wrapping

#### Wall Probing & Normal Smoothing
- **Probe origin & direction:** Casts a 5-ray fan along `_wall_into()` (projected horizontal inward direction `-wall_normal` when climbing, or `_forward()` when attempting latch):
  - **Center (chest):** height `1.0 m`
  - **Upper (head/lip):** height `1.55 m`
  - **Lower (shin):** height `0.45 m`
  - **Left / Right whiskers:** height `1.0 m`, offset `±0.32 m` along `wall_right`
- **Valid wall filter:** Ignores hits whose surface is walkable floor (`hit.normal.y >= cos(floor_max_angle)`, ≈ `0.64`) or severe ceiling (`hit.normal.y < -0.35`, > `~110°` overhang).
- **Normal averaging:** Averages valid hit normals (weighting center higher to stabilize around small voxel bumps) and exponentially smooths `_wall_normal` (`rate ~16 /s`) so movement stays crisp yet free of single-voxel jitter.
- **Wall-tangent basis (camera-independent):**
  - `wall_right = Vector3.UP.cross(_wall_normal).normalized()` (Godot right-hand rule: when facing a wall with normal `+Z`, `UP × +Z = +X`, climber's right).
  - `wall_up = _wall_normal.cross(wall_right).normalized()` (points directly up along sloped or slightly overhanging faces).
- **Standoff & raft carry:**
  - Computes signed distance error between the capsule center and target wall standoff (`STANDOFF = 0.45 m`, capsule radius `0.35 m` + `0.10 m` cushion) and applies a smooth normal correction velocity instead of a hard `into * 0.5` shove.
  - Preserves `_carry(wall)` from `RigidBody3D` colliders so clinging to or mantling onto a bobbing/drifting raft rides its linear and angular velocity cleanly.

#### Corner Wrapping, Slopes, Floors & Ceilings
- **Outer corner wrap (moving laterally):** When moving left/right (`abs(move.x) > 0.2`) and the leading whisker misses while the center or trailing whisker still hits, cast a short **wrap ray** starting slightly past the capsule edge (`leading * 0.45 + into * 0.55`) pointing back toward the trailing side (`-leading`). If it hits a valid climbable face, smoothly adopt the new face's normal and nudge around the corner.
- **Inner corner handling:** If `move_and_slide()` detects a new wall collision in the lateral travel direction whose normal is climbable and angled significantly from `_wall_normal`, smoothly blend onto the new wall face so the climber naturally transitions across concave corners.
- **Walkable slope exit:** If the averaged surface normal becomes walkable (`normal.y >= cos(floor_max_angle)`), smoothly exit `CLIMB` to `WALK` with a small forward step-up so resting ledges feel effortless.
- **Floor exit on climb-down:** While pushing down (`move.y > 0.35`), if the player touches a walkable floor (`is_on_floor()` or short downward foot ray hits `normal.y >= 0.64`), cleanly exit `CLIMB` to `WALK`.
- **Ceiling / severe overhang:** If pushing up hits a severe overhang (`normal.y < -0.35`) or overhead collision, clamp upward tangent velocity to `0` (allowing lateral or downward escape) instead of clipping or randomly detaching.

---

### 5.3 Movement Speeds, Lunge & Physics-Integrated Mantle

*(Numeric values are initial tuning proposals by the designer; builder may fine-tune slightly within feel bands during hand playtesting.)*

- **Base climbing speeds:**
  - Up / lateral: `2.2 m/s` (noticeably more responsive than old `1.2 m/s`, still slower than `5.0 m/s` walk / `8.0 m/s` sprint and bounded by grip so spraying/building stay king).
  - Down: `2.6 m/s`.
  - Smooth acceleration/deceleration (`~18 m/s²`) so starts and stops feel weighty rather than binary.
- **Directional Lunge (`Shift`):**
  - Duration: `0.24 s`; cooldown: `0.35 s` (from lunge start).
  - Peak speed: `~12.5 m/s` easing out over `0.24 s` (`~2.4–2.6 m` travel along the wall tangent).
  - Direction: normalized `(move.x * wall_right + clampf(-move.y, 0.0, 1.0) * wall_up)`; if `move` is neutral or purely down, defaults to `wall_up`.
  - Wall-hugging during lunge: stays in `CLIMB` while probing the wall each physics step; if the lunge lifts the climber to a lip, it seamlessly hands off to **Mantle**! If the lunge shoots off the side of a wall with no wrap face or ledge, exits cleanly to `WALK` preserving moderate upward/lateral momentum.
- **Proactive Lip Detection & Smooth Physics Mantle:**
  - **When Mantle triggers:**
    1. On latch attempt (`WALK` / `SWIM`) if a walkable ledge top (`normal.y >= 0.64`) is within `0.3 m .. 1.6 m` above the feet.
    2. Proactively during `CLIMB` when pushing upward (`move.y < -0.25`) or mid-lunge upward AND the **upper-head ray misses** while the **chest/lower rays hit** (or all rays miss at the top of a wall).
  - **Clearance check:** Downward ledge probes at `LEDGE_LOOKS` (`0.55 m, 0.95 m, 1.35 m` ahead) find the ledge top; capsule clearance is verified via `test_move` (up to `top.y + 0.08 m`, then over onto the ledge) so the player never clips into low ceilings or overhangs.
  - **Velocity-driven arc vault (no `Tween`):** Runs inside `ClimbController` for `0.26–0.34 s` (scaled gently by vertical rise):
    - Phase 1 (first ~60%): brisk smoothstep rise to clear the lip with a subtle forward lean, moving via `move_and_collide()` + raft `_carry` delta.
    - Phase 2 (last ~40%): smooth forward glide onto the ledge surface.
    - If an unexpected obstacle blocks `move_and_collide()` significantly mid-vault, abort cleanly to `WALK` without teleporting or snagging.
    - On completion: enter `WALK`, reset `peak_y`, and grant a small forward carry velocity (`~2.5 m/s` if holding `W`) so mantling flows straight into running.

---

### 5.4 Grip Budget, Clutch Window & Continuous Surface Slip

#### Grip Budget (`grip: float` in `[0.0, 1.0]`)
- **Idle dry hold:** `0.0 /s` drain (*BotW*-style — pause freely to look around).
- **Active dry climb:** `0.11 /s` drain (`~9 s` continuous climb ≈ `~19–20 m` vertical per bar).
- **Lunge cost:** `0.25` flat grip per lunge.
- **Clutch-lunge grace window (`PEAK`-style):**
  - When `grip` reaches `0.0` while in `CLIMB`, enter `_clutch_timer = 0.35 s` (only once per exhaustion; cannot re-trigger until refilled).
  - During the clutch window: climber slips downward slowly (`~1.2 m/s`), shudders visually, and the crosshair arc pulses red.
  - Pressing `Shift` during this window performs **one final clutch lunge** (marked `_clutch_used = true`). If the clutch lunge reaches a ledge/mantle or walkable slope, the climb is saved; otherwise, when the lunge finishes (or if `_clutch_timer` expires without lunging), detach to `WALK` with `_relatch_cd = 0.35 s`.
- **Refill:**
  - On walkable ground (`state == WALK and is_on_floor()`) or swimming (`state == SWIM`): refills at `0.65 /s` (full in `~1.5 s`), resetting `_clutch_used = false`.
  - Airborne (`WALK` and not on floor): **no refill** (prevents infinite kick-off → re-grab resets).

#### Continuous Surface Slip (`game/world/surface.gd`)
Replace binary hard-rejection in climbing with `Surface.slip_factor(s: Dictionary) -> float` returning `[0.0, 1.0]` (keep `Surface.is_slick(s)` delegating to `slip_factor(s) >= 0.35` if any external helper expects it):

| Surface Condition | `slip_factor` | Climbing & Hold Behavior |
|---|---|---|
| **Dry normal materials** | `0.0` | Full grip, `0.0 /s` idle drain, `1.0×` climb drain, no slipping. |
| **Wet** (`wetness > 0.25`), **Frosted** (`frost > 0.35`), **Oiled** (`oil > 0.25`) | `0.45 – 0.75` (scales smoothly with intensity; oil highest at `0.75`) | **Rhythmic *BotW* slips:** every `~0.9–1.2 s` of climbing, triggers a brief `0.22 s` downward slip burst (`~4.5 m/s` down ≈ `~0.9 m` lost) with camera shudder. Grip drain scales up (`1.0 + 1.4 * slip_factor`). Mild slow idle slide (`~0.5 m/s`) only when `slip_factor >= 0.65` (heavy oil/soak). Lunges interrupt/punch through the slip cycle. |
| **`Mat.GLASS` or `Mat.ICE`** | `1.0` | **Continuous fast slide + dampened vertical lunge (User-Decided):** slides downward continuously (`~2.8 m/s`) even when hanging still (and stays active during lunges), burns grip rapidly (`0.38 /s` idle or climbing), and dampens vertical lunge lift to `~0.35×` (`~4.4 m/s` peak) while keeping lateral lunge responsive (`~0.85×`). Players can still frantically catch glass/ice, dodge sideways to dry terrain, or kick off—without chaining lunges straight up sheer glass/cryo towers. |

*(Sampling note: read surface chemistry/material via `Surface.read_hit(city, wall_hit)`—which is already cheaper than `Surface.read()`—throttled to ~10 Hz or on significant position change so multi-ray probing stays fast on voxel chunks.)*

#### Weather, Exposure & Rising Flood Rules *(Agent Calls — Anti-Exploit Consistency)*
- **Heatwave (`game/player/exposure.gd`):** Update `_dry_footing(p)` to accept `p.state == Player.WALK or p.state == Player.CLIMB` (using `p.floor_contact()`, which already returns the held wall collider & point in `CLIMB`), so hanging motionless on a dry wall cannot dodge or clear Heatwave Scorch.
- **Cyclone Wind (`game/player/player.gd` + `climb.gd`):** Expose the current active wind acceleration (`_blown` when `Engine.get_physics_frames() <= _blown_until`) to `ClimbController`. While in `CLIMB`, active wind push drains grip proportionally (e.g., `wind_accel / 35.0` per second) and pushes slightly along the wall tangent; if exposed wind acceleration exceeds a strong-squall threshold (`>= 18.0 m/s²`), strip the climber off the wall via `release_climb()` with an outward fling so windward skyscraper faces cannot be AFK-camped in a Cyclone.
- **Submersion & Harmful Night Water (`game/player/player.gd` + `climb.gd`):**
  - Factor Harmful Night Water damage (`NIGHT_WATER * dt`) out of `_swim()` into `_physics_process()` whenever `city.flood.harmful` and chest water depth `> SWIM_DEPTH`, so immersed climbers still take `14 HP/s`.
  - Detach `CLIMB → SWIM` if water rises to head/neck depth (`depth_at(feet + Vector3.UP * (EYE_HEIGHT - 0.15)) > 0.0`) OR if the climber actively moves/slides downward (`velocity.y < -0.2`) into `water > SWIM_DEPTH`. Entering `CLIMB` from `SWIM` at chest depth stays unrestricted so climbing *up* out of the sea works cleanly every time.

---

### 5.5 First-Person Camera Feel (No 3D Hands)

Because `Player` has no first-person arms, physicality is conveyed through subtle, responsive camera motion computed by `ClimbController` and applied non-destructively onto `player.camera`:

- **Base state preservation:** `Player` tracks `_look_pitch: float` (updated by mouse motion and `look_at_point`) and `const EYE_HEIGHT := 1.65`, `const BASE_FOV := 80.0`. Every frame, `camera.position`, `camera.rotation.x`, `camera.rotation.z`, and `camera.fov` are composed as `base + climb_offset`, smoothly decaying offsets back to `0` when not climbing/mantling. `_swim()` uses `EYE_HEIGHT` instead of `camera.position.y`.
- **Feel cues (subtle, non-nauseating):**
  - **Hand-over-hand climb rhythm:** Driven by cumulative distance moved along the wall (`_step_dist`); every `~0.55 m` alternates left/right reach with a gentle vertical bob (`±0.032 m`), slight lateral sway (`±0.022 m`), and tiny reach roll (`±1.5°`).
  - **Latch thud:** Short downward dip (`-0.055 m`) damped back via spring/exponential recovery on grabbing a wall.
  - **Lunge surge:** Brief `+4.5°` FOV kick and upward camera punch decaying smoothly over the `0.24 s` lunge.
  - **Mantle vault:** Slight downward crouch/pull dip (`-0.08 m`) entering the vault, rising smoothly back to `EYE_HEIGHT` as the player steps onto the ledge.
  - **Slip & clutch shudder:** High-frequency low-amplitude lateral/vertical camera jitter (`±0.015 m`, `±1.2°` roll) during slip pulses and during the `0.35 s` clutch-lunge grace window.

---

### 5.6 Contextual Radial Grip Arc (`game/ui/crosshair.gd` & `game/ui/hud.gd`)

- **Placement & look:** Drawn directly in `Crosshair._draw()` around the existing cream center dot (`radius ~18 px`, `width ~3.5 px`, clockwise from top `-PI/2`), using `UiTheme` colors (`UiTheme.INK` recessed backing ring + `UiTheme.LIME` normal fill, `UiTheme.GOLD` below `0.35`, pulsing `UiTheme.HEALTH_LOW_TOP` red during the clutch window, and shifting toward `UiTheme.CYAN` with a slight shake offset during active slip pulses).
- **Contextual visibility:**
  - `alpha = 0.0` (completely invisible) whenever `grip >= 0.995` and the player is not climbing/mantling.
  - Smoothly fades in (`~0.12 s`) the moment the player latches onto a wall; remains visible while refilling on ground/water until full, then smoothly fades out (`~0.25 s`).
- **Spring & headless safety:** Uses `UiSpring` (matching `Bar`) for smooth grip-fraction chase on lunge chunks, and respects `UiTransitions.is_enabled(self)` so transitions snap cleanly when disabled.
- **Data flow:** `HUD` reads `player.climb` state (`grip`, `is_climbing()`, `in_clutch()`, `is_slipping()`, `slip_factor`) in `_process(dt)` and pushes lightweight values into `Crosshair` (redrawing only when values change visibly). Zero additions to `BarStack`.

---

### 5.7 Files Touched & Design Docs Sync

- **New:** `game/player/climb.gd` (`class_name ClimbController extends Node`)
- **Modified:**
  - `game/player/player.gd` — instantiate/wire `ClimbController` as child node (`&"Climb"`), delegate `CLIMB`/mantle ticks, `floor_contact()`, `release_climb()`, `die()`, wind-push accessor, Harmful Night Water damage outside `_swim()`, and non-destructive camera offset composition; fix `_swim()` to use `EYE_HEIGHT`.
  - `game/player/exposure.gd` — treat dry `Player.CLIMB` walls via `floor_contact()` as dry footing for Heatwave Scorch.
  - `game/world/surface.gd` — add `Surface.slip_factor(s: Dictionary) -> float`, delegate `is_slick(s)` to it.
  - `game/ui/crosshair.gd` & `game/ui/hud.gd` — wire contextual radial grip arc around the crosshair dot.
  - `docs/design-docs/flooded_city_tower_gdd.md` (§2 Anti-Goals, §3.1, §3.4) & `docs/design-docs/balancing-and-pacing.md` (§2.1) — update climbing speed, sticky cling controls, light contextual grip, directional lunge + clutch save, and continuous slickness rules.

---

## 6. What's Left to the Builder

- Exact ray coordinates/weights of the 5-ray probe fan and outer-corner wrap probe distances (tuned cleanly around the `0.35 m` capsule radius and `dk_voxel` surface irregularity).
- Exact curve shapes and micro-tuning of camera bob/roll/FOV recovery, slip-pulse cadence, and lunge ease-out curve within the subtle ranges above.
- Antialiased arc segment count, fade timings, and slip visual polish in `Crosshair._draw()` consistent with `UiTheme`.
- Any small edge-case polish discovered during manual playtesting (e.g., handling a wall that gets carved away or destroyed under the climber's hands—gracefully dropping to `WALK`).
