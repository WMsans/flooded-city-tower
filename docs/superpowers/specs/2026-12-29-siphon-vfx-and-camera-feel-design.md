# Siphon Fracture VFX & Unified Camera Feel / Screenshake Manager

Date: 2026-12-29. Project: **Flooded City Tower** (Godot 4.8, Forward Plus, Jolt Physics).

---

## 1. Intent & Why

Siphoning is half of the core verb loop, yet right now carved voxels, rafts, and debris simply blink out of existence with zero world-space feedback (only a HUD bar bounce). Adding crisp, material-matched fracture particles inspired by `dk-voxel-engine`'s `VoxelDebris`—where broken chips pop loose, curve into the player's nozzle, and scatter a few real tumbling crumbs + dust—makes every siphon pulse tactile and readable.

At the same time, camera motion currently lives ad-hoc inside `ClimbController` (`game/player/climb.gd`), while every other impactful event in the game (siphoning, spraying, explosions, falling storm debris, lightning strikes, steam geysers, rubber bounces, hard landings, and taking damage) produces zero camera feel. Extracting all climbing camera effects out of `ClimbController` into one unified `CameraFeel` manager—keeping every climbing effect intact—and wiring all impactful gameplay events into that same manager gives the whole game cohesive, controlled, comfortable camera punch.

Success:
- Every siphon target (terrain, voxel fragments, loose/floating debris, flood water) has distinct, responsive, material-matched 3D particle feedback that reads unmistakably as matter fracturing and getting pulled into the tank.
- `ClimbController` owns zero camera math; all five existing climbing camera effects feel identical via the new `CameraFeel` node mounted directly in `game/player/player.tscn`.
- Siphoning, spraying, close blast, explosions, storm debris, lightning, geysers, rubber bounces, hard landings, damage, and Cyclone wind gusts all drive smooth, capped, readable camera feel through one unified system.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Unified `CameraFeel` component (`game/player/camera_feel.gd`), placed directly in `game/player/player.tscn`:** Single owner of all camera position, rotation (pitch/yaw/roll), and FOV offsets composed non-destructively in `Player._apply_camera()`. Combines trauma-driven smooth noise shake, spring-damped directional/FOV kicks, and named sustained pose channels.
- **Zero-autoload world shake broadcast:** Static helper `CameraFeel.shake_at(...)` lets world-level systems (`Blast`, `StormDebris`, `Weather`) deliver distance-attenuated trauma and directional kicks to local players in both `game/main.tscn` and `game/debug/white_room.tscn`.
- **Full climbing camera refactor (`game/player/climb.gd`):** Move all five climbing camera effects (hand-over-hand bob/roll, latch dip, lunge lift + FOV surge, mantle crouch dip, and slip/clutch/fail shudder) out of `ClimbController` into `CameraFeel` with identical feel.
- **Complete screenshake event roster:** Wire siphon, spray (recoil/radius-scaled), close blast, explosions, storm debris, lightning strikes, rubber/charged-rubber bounces, steam geysers, hard landings, discrete & DoT damage, and Cyclone wind buffeting into `CameraFeel` with per-source rate caps so rapid-fire relics and DoTs stay readable.
- **Hybrid Siphon VFX (`game/look/siphon_vfx.gd`), placed directly in `game/player/player.tscn`:**
  - ~75% of carved chips pop outward along the surface normal and curve into a live camera-space intake anchor at the lower-right of the view, shrinking cleanly on arrival (pooled analytic `MeshInstance3D`s with exact triplanar inner-material textures).
  - ~25% of carved chips spawn as tightly capped, short-lived, non-collectible `RigidBody3D` crumbs (`collision_layer = 0`, `collision_mask = 1`) that bounce and tumble off voxel ledges like `dk-voxel-engine`'s `VoxelDebris`.
  - Material-tinted dust puffs at the carve site, dedicated water-droplet pull + surface splash for flood siphon, and chip bursts for loose/floating debris collection.
- **Sharper shared shard meshes (`game/world/terrain_debris.gd`):** Upgrade `TerrainDebris`'s 4 icosahedron variants to 8–10 flat-faceted fracture-cut chips (ported from `dk-voxel-engine/demo/shards/make_shards.gd`) and share meshes, convex shapes, triplanar materials, and albedo colors with `SiphonVfx`.

### Non-Goals
- **No 3D first-person nozzle/viewmodel** (chips curve into a camera-space lower-right intake anchor off-frame).
- **No audio system** or new sound effects.
- **No gameplay balance changes** to siphon yield, spray recoil physics, climbing physics, or damage numbers (camera pitch/yaw shake naturally jostles the aimed crosshair; `SkyhookRecoilRelic`'s `-45°` downward trigger reads unshaken look pitch so upward spray kick never cancels mid-air rocket jumps).
- **No autoloads in `project.godot`** (follows the repo's zero-autoload architecture).
- **No tests:** Per `AGENTS.md`, no tests are allowed in this repository; do not create, restore, or run tests or add a `tests/` directory.

### Anti-Goals (Failure Modes to Prevent)
- **Infinite material loops or blocked aim:** Cosmetic siphon crumbs must never carry `terrain_piece` metadata, must never sit on `TerrainDebris.DEBRIS_LAYER` (layer 8) or solid layer 1, and must never collide with the player capsule or intercept siphon/spray raycasts.
- **Permanent camera drift:** Trauma, kicks, and channels must never mutate `Player._look_pitch`, `Player.EYE_HEIGHT`, or `Player.BASE_FOV`; offsets compose cleanly each frame and reset to zero on death or inactive state.
- **Relic/DoT camera seizure:** Late-game high-`FIRE_RATE` / high-`DIG_RATE` relics or continuous DoTs (fire, night water, surge steam) must never pin the screen in unreadable shaking.
- **Physics/allocation stutter under rapid siphoning:** Both the homing chip pool and stray crumb pool must enforce strict caps with oldest-eviction/reuse; headless runs (`DisplayServer.get_name() == "headless"`) must skip all 3D siphon VFX cleanly.
- **Water siphon spawning inside the camera:** `_siphon_flood()` currently passes `player.camera.global_position` as its pulse point; VFX must receive the actual aimed water surface point instead.

---

## 3. Constraints Found in the Codebase

- **Zero Autoloads & Scene Ownership:** `project.godot` has no autoloads. `Player` (`game/player/player.tscn`) is instanced identically in `game/main.tscn` and `game/debug/white_room.tscn`. Per user direction, `CameraFeel` must be added directly as a child node in `game/player/player.tscn` (NOT dynamically created inside `_ready()`/`start()`). `SiphonVfx` should likewise sit directly in `game/player/player.tscn`.
- **Single Camera Choke Point:** `Player._apply_camera()` in `game/player/player.gd` is the sole place applying offsets onto `$Camera` using `_look_pitch`, `EYE_HEIGHT = 1.65`, and `BASE_FOV = 80.0`. `SiphonSprayer`, `VoxelFlames`, and `Creative` read `player.camera.global_position` and `player.camera.global_basis`. Keeping `SiphonSprayer` reading `camera.global_basis` keeps the fixed center crosshair aligned with the carved/sprayed voxel; `SkyhookRecoilRelic` reads unshaken look pitch (`player.look_pitch()`) so upward recoil kick doesn't break consecutive `-45°` rocket-spray jumps.
- **Textured Materials Have White `color_a`/`color_b`:** 16 of 25 materials in `game/materials/city_materials.tres` set `color_a = color_b = Color(1, 1, 1, 1)` because their color lives in their albedo PNG textures. `UiTheme.MAT_COLORS` already holds curated swatches for all 25 materials; hoisting that swatch map into `Mat` (`game/materials/material_ids.gd`) lets both `UiTheme` and `TerrainDebris.material_color()` share accurate swatches with zero `world -> ui` dependency.
- **Collectible Debris vs. Cosmetic Crumbs:** `TerrainDebris` (`game/world/terrain_debris.gd`) places collectible shards on `DEBRIS_LAYER = 8` (and floating chunks on `1 | 8`) with `terrain_piece` metadata. `SiphonSprayer` raycasts mask `1 | TerrainDebris.DEBRIS_LAYER`. Setting cosmetic crumbs to `collision_layer = 0` and `collision_mask = 1` guarantees they collide with terrain/rafts while remaining completely invisible to player movement, siphon rays, close-blast queries, and each other.
- **Multi-Material Digs:** A single `dig_sphere()` returns `removed: Dictionary` mapping multiple `material_id: int -> volume: float` (e.g., concrete + rubble + timber). `TerrainDebris.shard_material(material_id)` caches one triplanar `StandardMaterial3D` per material ID (resolving `inner_material`). `MeshInstance3D` chips can bind the exact material per chip, whereas a single `GPUParticles3D` can only bind one material.
- **`Player.hurt()` Callers:** Used for both discrete hits (`Blast.CHIP`, `StormDebris.HIT`, `Weather.BOLT`, `Weather.PULSE`, `Fall.landing`, `ChemBody._scald`) and per-frame DoTs (`Player._suffer` burning/charged, `NIGHT_WATER * dt`, `Weather._surge_steam`). Distinguishing discrete (`amount >= 2.0`) vs. per-frame DoT (`amount < 2.0`) preserves all existing `hurt(amount)` call sites with zero signature breakage.
- **Weather/Debris Lifetimes:** `Weather` is created in `main.gd` (absent in `white_room.tscn`), and `StormDebris` is created/freed dynamically under `Weather` only on Storm Debris nights. Broadcasting via `CameraFeel.shake_at(get_tree(), ...)` decouples world emitters from `Player` and works seamlessly in every scene.

---

## 4. Approaches Considered

1. **Approach 1 — Per-Player `CameraFeel` + Pure Analytic `SiphonVfx` Pool:**
   - Zero-autoload `CameraFeel` node on `Player` + pre-allocated analytic `MeshInstance3D` pool for both sucked chips and gravity-arcing crumbs (no `RigidBody3D`s).
   - *Trade-off:* Lowest possible physics overhead, but stray crumbs cannot genuinely bounce/tumble off irregular voxel ledges like `dk-voxel-engine`.
2. **Approach 2 — Per-Player `CameraFeel` + Analytic Homing Chips & Capped Terrain-Bouncing Crumbs *(Chosen)*:**
   - Zero-autoload `CameraFeel` node placed directly in `game/player/player.tscn` with static `CameraFeel.shake_at(...)` broadcast helper.
   - `SiphonVfx` placed directly in `game/player/player.tscn`, combining a pre-allocated `MeshInstance3D` pool for the ~75% vacuumed homing chips (full triplanar per-material fidelity + tight nozzle tracking), a tightly capped pool (max `28`) of short-lived `RigidBody3D` crumbs (`layer = 0, mask = 1`) for the ~25% stray tumbling bits, and manually emitted `GPUParticles3D` dust/water puffs.
   - *Why chosen:* Matches the project's component-based, zero-autoload architecture, keeps exact triplanar multi-material visuals on every chip, guarantees smooth nozzle homing even while moving/turning, and delivers authentic `dk-voxel-engine` bouncing rubble for the stray crumbs with negligible Jolt cost.
3. **Approach 3 — Global `ScreenShake` Autoload + GPU Particles with Camera Attractor:**
   - Register a global autoload singleton and pull `GPUParticles3D` toward the camera via `GPUParticlesAttractorSphere3D`.
   - *Why rejected:* Breaks the repo's zero-autoload convention, loses per-material triplanar textures on multi-material digs, and GPU attractors tend to orbit/overshoot rather than cleanly disappearing into the intake.

---

## 5. Design Specification

### 5.1 Unified Camera Feel & Screenshake Manager (`game/player/camera_feel.gd`)

#### Scene Placement & Wiring (User-Decided)
- `CameraFeel` (`class_name CameraFeel extends Node`) is added **directly as a child node** named `CameraFeel` under `Player` in `game/player/player.tscn` (sibling to `Shape`, `Camera`, `Viewer`, `Sprayer`), NOT dynamically constructed in `Player._ready()`.
- `Player` references it via `@onready var camera_feel: CameraFeel = get_node_or_null(^"CameraFeel") as CameraFeel` (safe null guard if any non-scene script instantiates `Player` directly).
- `CameraFeel` exposes `@export var intensity: float = 1.0` *(agent call: uniform global camera-motion multiplier clamped `>= 0.0`, applied across all three layers—trauma, kicks, channels, and shudder—so `0.0` cleanly leaves pure base eye height + mouse look without splitting climbing cues in half)*.

#### Three Composed Layers
`CameraFeel` computes three outputs each physics tick (`step(dt: float)`):
- `pos_offset: Vector3` (local camera position offset in metres)
- `rot_offset: Vector3` (local Euler offset in radians: `x` = pitch, `y` = yaw, `z` = roll)
- `fov_offset: float` (degrees added to `Player.BASE_FOV`)

These outputs are the sum of three clean layers:

1. **Trauma Noise Shake (impulses & sustained rumble):**
   - Scalar `trauma` in `[0.0, 1.0]`, decaying linearly at `TRAUMA_DECAY = 1.65 /s`.
   - Effective shake amplitude uses quadratic falloff: `shake = trauma * trauma` (sharp initial punch, smooth natural decay; `intensity` scales the final summed offsets uniformly across all three layers).
   - Driven by continuous smooth multi-axis noise (`FastNoiseLite` simplex or smooth prime-frequency harmonics sampled at advancing `_noise_time`, never raw `randf()` per frame):
     - Max positional offset: `±0.055 m` X/Y (subtle Z `±0.02 m`).
     - Max rotational offset: `±2.4°` pitch, `±1.8°` yaw, `±3.6°` roll.
   - Supports **per-source rate/ceiling control** on `add_trauma(amount, source := &"", max_trauma := 1.0, min_interval := 0.0)`:
     - If `source != &""` and `min_interval > 0.0` and less than `min_interval` seconds have passed since the last trigger from `source`, ignore or scale down cleanly.
     - Raises `trauma` by `amount` up to `minf(max_trauma, 1.0)` (so rapid small pulses like siphon or base spray never stack past their ceiling, while a sudden explosion with `max_trauma = 1.0` still punches right over them!).
2. **Spring-Damped Directional & FOV Kicks:**
   - Second-order damped spring state for translational kick (`_kick_pos`, `_kick_pos_vel`), rotational kick (`_kick_rot`, `_kick_rot_vel`), and FOV kick (`_kick_fov`, `_kick_fov_vel`), with crisp recovery (stiffness ~`180–240`, near-critical damping ~`20–26` so kicks punch out and return smoothly without sluggish wobble).
   - Public method: `add_kick(pos := Vector3.ZERO, rot := Vector3.ZERO, fov := 0.0, instant_pos := Vector3.ZERO, instant_fov := 0.0)`:
     - Supports both velocity-driven spring punches (recoil kickback, landing thud, damage flinch, bounce launch) and direct damped offsets (exact migration of climbing's latch dip `-0.055 m` and lunge lift `+0.04 m` / `+4.5°` FOV).
3. **Named Sustained Pose & Shudder Channels:**
   - `set_channel(id: StringName, pos := Vector3.ZERO, rot := Vector3.ZERO, fov := 0.0)` and `clear_channel(id: StringName)`:
     - Each frame, `CameraFeel` sums active target channels and exponentially smooths the summed channel pose (`k = 1.0 - exp(-14.0 * dt)`—matching `ClimbController`'s exact previous smoothing rate!), snapping to exact zero below epsilon when no channels are active.
   - `set_shudder(id: StringName, strength: float, down_bias := 0.0)` and `clear_shudder(id: StringName)`:
     - Drives continuous high-frequency low-amplitude shudder (used by climbing slip bursts, clutch window, and failed catch) smoothly layered into `pos_offset` and `rot_offset.z` without fighting discrete `trauma` decay.

#### World Broadcast Helper & Lifecycle
- `static func shake_at(tree: SceneTree, origin: Vector3, max_radius: float, peak_trauma: float, kick_strength := 0.0, source := &"", max_trauma := 1.0) -> void`:
  - Iterates `tree.get_nodes_in_group(&"player")`.
  - For each living local `Player` with `camera_feel != null`, computes `d = p.camera.global_position.distance_to(origin)`.
  - If `d < max_radius`, computes `falloff = pow(1.0 - d / max_radius, 2.0)` and calls `p.camera_feel.add_trauma(peak_trauma * falloff, source, max_trauma)`.
  - If `kick_strength > 0.0`, transforms `(p.camera.global_position - origin).normalized()` into camera-local space and applies a small directional away-kick scaled by `kick_strength * falloff`.
- `reset() -> void`: zeroes `trauma`, all spring states, all active channels/shudders, per-source cooldown timestamps, and outputs (`pos_offset`, `rot_offset`, `fov_offset`). Called on `Player.die()` and when `not player.active`.

#### Integration in `Player` (`game/player/player.gd`)
- `Player._apply_camera()` becomes:
  ```gdscript
  func _apply_camera() -> void:
      if camera == null:
          return
      var pos := camera_feel.pos_offset if camera_feel != null else Vector3.ZERO
      var rot := camera_feel.rot_offset if camera_feel != null else Vector3.ZERO
      var fov := camera_feel.fov_offset if camera_feel != null else 0.0
      camera.position = Vector3(0.0, EYE_HEIGHT, 0.0) + pos
      camera.rotation = Vector3(_look_pitch + rot.x, rot.y, rot.z)
      camera.fov = BASE_FOV + fov
  ```
- **Aim & Crosshair Alignment (User-Decided):** `SiphonSprayer` and aim rays continue reading `player.camera.global_position` and `player.camera.global_basis` so whatever is under the center-screen crosshair is always where siphon/spray hits (classic FPS recoil/shake feel). `Player` exposes `look_pitch() -> float` returning unshaken `_look_pitch`, and `SkyhookRecoilRelic.on_shot()` uses `rad_to_deg(player.look_pitch())` for its `-45°` downward gate so upward recoil kick never cancels consecutive mid-air rocket-spray shots.
- In `Player._physics_process(dt)`:
  - Update Cyclone wind buffet channel from `_active_wind()` before stepping `camera_feel`.
  - Call `camera_feel.step(dt)` once right before `_apply_camera()` (replacing `climb.step_camera_feel(dt)`).
  - In `Player.die()`, call `camera_feel.reset()` before `_apply_camera()`.

---

### 5.2 Climbing Camera Refactor (`game/player/climb.gd`)

All five existing climbing camera effects are preserved with identical feel, while removing `cam_pos_offset`, `cam_roll`, `cam_fov_offset`, and `step_camera_feel()` completely from `ClimbController`:

| Climbing Effect | Old `climb.gd` Implementation | New `CameraFeel` Routing |
|---|---|---|
| **Hand-over-hand bob & roll** | `bob_pos = (sin(ph)*0.022, sin(ph*2)*0.032, 0)`, `bob_roll = sin(ph)*1.5°` | `step_climb()` updates `camera_feel.set_channel(&"climb_bob", bob_pos, Vector3(0, 0, bob_roll))` while moving; clears channel when idle or off-wall. |
| **Latch dip** | `_latch_dip = -0.055`, decayed at `10 /s` | `_enter_climb()` fires `camera_feel.add_kick(...)` with downward `-0.055 m` dip. |
| **Lunge lift + FOV kick** | `lunge_pos = UP * 0.04`, `fov = +4.5°` decaying over `LUNGE_DURATION` | Lunge trigger pushes a short channel or spring kick (`+0.04 m` Y, `+4.5°` FOV) decaying over `0.24 s`. |
| **Mantle crouch dip** | `mantle_pos.y = -0.08 * (1 - smoothstep(0, 0.6, _mantle_t))` | `step_mantle()` updates `camera_feel.set_channel(&"climb_mantle", Vector3(0, dip, 0))`; clears on mantle exit/abort. |
| **Slip / clutch / fail shudder** | High-freq sine `shudder_pos` (±0.015 m), `shudder_roll` (±1.2°), fail-catch `-0.02 m` dip | `climb.gd` updates `camera_feel.set_shudder(&"climb_shudder", 1.0, down_bias)` while `_slip_burst > 0`, `in_clutch()`, or `_fail_shudder > 0`; clears otherwise. |

`ClimbController.release()` and `ClimbController.reset_on_death()` clear `&"climb_bob"`, `&"climb_mantle"`, `&"climb_lunge"`, and `&"climb_shudder"` on `camera_feel`.

---

### 5.3 Unified Screenshake Event Roster

*(Values are initial calibrated targets; builder may micro-tune within feel bands during manual playtesting.)*

| Event | Trigger Location | Shake / Kick Profile | Guardrails / Attenuation |
|---|---|---|---|
| **Climbing (all 5)** | `game/player/climb.gd` | Identical to existing bob/roll, latch dip, lunge lift+FOV, mantle dip, slip/clutch/fail shudder. | Managed via channels/kicks; zeroed on release/death. |
| **Siphon — Terrain / Fragment** | `game/player/siphon_sprayer.gd` (`_store_dig`) | Trauma `0.13 + clampf((dig_r - 1.0) * 0.035, 0.0, 0.14)` + tiny inward/forward tug kick (`+Z` `-0.012 m`, subtle pitch). | `source = &"siphon"`, `max_trauma = 0.34`, `min_interval = 0.07 s` so high `DIG_RATE` relics feel rhythmic, not blinding. |
| **Siphon — Loose Debris** | `game/player/siphon_sprayer.gd` (`_siphon_debris`) | Collect: snappy micro-pop trauma `0.12` + tiny pull kick. First-click water loosen: trauma `0.08`. | `source = &"siphon"`, `max_trauma = 0.25`. |
| **Siphon — Flood Water** | `game/player/siphon_sprayer.gd` (`_siphon_flood`) | Soft gentle flow tremor: trauma `0.08`. | `source = &"siphon_water"`, `max_trauma = 0.16`, `min_interval = 0.10 s`. |
| **Spray — Shot Fired** | `game/player/siphon_sprayer.gd` (`spray_once`) | Directional kickback: local `+Z` backward punch (`0.015–0.055 m`), upward pitch kick (`+0.5°` to `+2.8°`), slight random roll sign, and trauma `0.12–0.46` scaled smoothly by `shot.recoil` & `shot.radius` (e.g., `power = clampf((shot.recoil / 0.6) * 0.55 + (shot.radius / 0.75) * 0.45, 0.5, 3.2)`). Echo volleys (`_step_echoes`) add a tiny secondary rattle (~30% of shot). | `source = &"spray"`, `max_trauma = clampf(0.28 + 0.12 * power, 0.28, 0.68)`, `min_interval = 0.05 s` so Overpressure/Mortar/Skyhook Recoil kick hard while rapid Stream stays comfortable. |
| **Spray — Close Blast** | `game/player/siphon_sprayer.gd` (`close_blast`) | Sharp shove thump: trauma `0.28` + brief backward `Z` kick (`0.03 m`) + `+1.2°` pitch kick. | `source = &"close_blast"`, `max_trauma = 0.45`. |
| **Explosions** | `game/behaviours/blast.gd` (`_on_exploded`) | `CameraFeel.shake_at(...)`: `max_radius = maxf(r * 6.0, 28.0)`, `peak_trauma = clampf(0.55 + r * 0.08, 0.55, 1.0)`, away-kick `0.045 m`. | Quadratic distance falloff; players caught in launch also get a slight `+3.0°` launch FOV kick via `_on_bounced(&"blast")`. |
| **Storm Debris Impact** | `game/run/storm_debris.gd` (`_impact`, `_hit_players`) | Nearby impact: `CameraFeel.shake_at(...)` with `max_radius = 24.0`, `peak_trauma = 0.38`, kick `0.025 m`. Direct player hit adds trauma `0.45` + directional knockback flinch. | Distance-attenuated; direct hit merges cleanly under the `[0, 1]` trauma cap. |
| **Lightning Strike** | `game/run/weather.gd` (`_resolve_strike`) | Nearby bolt: `CameraFeel.shake_at(...)` with `max_radius = 42.0`, `peak_trauma = 0.52`, kick `0.03 m`. Direct bolt / conducted shock hit adds sharp trauma (`0.55` / `0.35`) + roll flinch. | Even if strike also craters via `world.explode()`, shared trauma clamp prevents overshooting `1.0`. |
| **Rubber / Charged Rubber / Geyser Bounce** | `game/player/player.gd` (`_on_bounced`) | `&"rubber"`: trauma `0.18`, upward kick + `+2.5°` FOV pop. `&"charged_rubber"`: trauma `0.38`, strong upward kick + `+5.0°` FOV pop. `&"steam"` (geyser): trauma `0.44`, upward lift kick + `+4.0°` FOV pop. | Triggers once per bounce/eruption. |
| **Hard Landings** | `game/player/player.gd` (`_walk` landing) | Ignored below `drop = 1.5 m`. Above `1.5 m`: `t = clampf((drop - 1.5) / 10.5, 0.0, 1.0)`; downward dip kick `-0.035` to `-0.15 m`, slight pitch-down nod, trauma `0.10` to `0.55`. Scaled `×0.45` on `Mat.FOAM` / `Mat.RUBBER`. | Keeps normal walk/jump steps completely clean. |
| **Taking Damage** | `game/player/player.gd` (`hurt`) | Discrete (`amount >= 2.0`): trauma `clampf(0.18 + amount * 0.012, 0.22, 0.65)` + crisp roll/pitch flinch (`source = &"hurt"`, `min_interval = 0.18 s`). Per-frame DoT (`amount < 2.0`, burning/night water/surge steam): subtle micro-tremor trauma `0.09` (`source = &"dot"`, `max_trauma = 0.16`, `min_interval = 0.45 s`). | Prevents DoT seizure and double-slamming when Blast + Bolt hit on the same frame. |
| **Cyclone Wind Buffeting** | `game/player/player.gd` (`_physics_process`) | When `_active_wind().length() > 4.0`: low-frequency slow sway channel (`&"wind_buffet"`) scaling gently from `0.0` at `4.0 m/s²` to `±0.012 m` / `±0.65°` roll at `18.0 m/s²`. | Clears smoothly to zero in shelter or lulls. |

---

### 5.4 Hybrid Siphon VFX (`game/look/siphon_vfx.gd` & `game/world/terrain_debris.gd`)

#### Scene Placement & Headless Safety
- `SiphonVfx` (`class_name SiphonVfx extends Node3D`) is added directly as a child node named `SiphonVfx` under `Player` in `game/player/player.tscn` (`@onready var siphon_vfx: SiphonVfx = get_node_or_null(^"SiphonVfx") as SiphonVfx` on `Player`, called by `SiphonSprayer`).
- When `DisplayServer.get_name() == "headless"` (or when `not player.is_local` if desired, though visual VFX is also fine for visible players), `SiphonVfx` stays dormant and skips all allocations/emissions.

#### Shared Cut-Shard Mesh Upgrade (`game/world/terrain_debris.gd`)
- Upgrade `TerrainDebris.SHARD_VARIANTS` from `4` to `8` (or `10`) and replace the simple icosahedron jitter in `_build_shard_mesh(variant)` with `dk-voxel-engine`'s plane-sliced low-poly faceted chip generator (`demo/shards/make_shards.gd`: coarse sphere, aspect squash, vertex jitter keeping seam/pole vertices welded, 1–3 random fracture `Plane` cuts, flat-shaded normals, normalized to the existing `~0.24–0.32 m` radius so collectible debris and sprayed projectiles retain their exact physical footprint while looking much crisper).
- Add two tiny helper methods on `TerrainDebris`:
  - `shard_shape(index: int) -> Shape3D` — returns the cached convex shape for variant `index`.
  - `material_color(material_id: int) -> Color` *(agent call)* — resolves `inner_material` on `material_set` if present, then looks up the curated material swatch in `Mat.color(resolved_id, fallback)` (hoisted from `UiTheme.MAT_COLORS` into `game/materials/material_ids.gd`, with `UiTheme` delegating to `Mat.COLORS` so textured materials like Concrete, Rubble, Brick, and Foliage emit accurately tinted dust instead of white, with zero `world -> ui` dependency).

#### Accurate Siphon Target Data (`game/player/siphon_sprayer.gd`)
Pass world hit point, surface normal, material/removed breakdown, and dig radius from each siphon path into `SiphonVfx`:
- **Terrain (`_siphon_terrain`) & Fragment (`_siphon_fragment`):** `point`, `normal` (`terrain.normal` / `phys.normal`), `removed: Dictionary`, `dig_radius()`.
- **Loose Debris / Floating Chunk (`_siphon_debris`):**
  - On collect: `vfx.emit_debris_collect(piece.global_position, mat, piece_value)` (spawns a small burst of 3–6 chips matching `mat` that zip straight into the intake + small dust puff).
  - On first-click water loosen (`_requires_second_siphon` returns true): `vfx.emit_debris_loosen(point, mat)` (spawns 2–3 small tumbling crumbs + light water splash puff so the first click clearly communicates "loosening" instead of feeling broken!).
- **Flood Water (`_siphon_flood`):** Fix `_siphon_flood(hit_point: Vector3)` to compute the actual aimed water point `from + dir * d_water` when aiming at the sea surface from above (or `from + dir * minf(2.5, span)` when submerged), passing `hit_point` to `vfx.emit_water_siphon(hit_point, dig_radius())` instead of `player.camera.global_position`.

#### Three Visual Layers Inside `SiphonVfx`

1. **Vacuumed Homing Chips (~75% of carved chips — pre-allocated `MeshInstance3D` pool):**
   - **Pool size:** `MAX_HOMING := 72` pre-allocated `MeshInstance3D` nodes (`top_level = true`, `visible = false`, `cast_shadow = SHADOW_CASTING_SETTING_OFF`). When full, recycle the oldest active chip cleanly.
   - **Per-pulse count:** `clampi(roundi(3.0 + dig_radius * 2.4), 4, 14)` chips distributed across the materials in `removed` proportionally to each material's removed volume.
   - **Spawn placement:** Random point around `at` within `minf(dig_radius * 0.65, 2.2)` metres, biased slightly outward along `normal`. Scale `0.35–0.70` (slightly larger with bigger `dig_radius`), bound to `debris.shard_mesh(variant)` and `debris.shard_material(mat_id)`.
   - **Two-phase analytic motion in `_process(dt)`:**
     - **Phase 1 — Fracture Pop (`t < pop_time`, `0.06–0.11 s`):** Moves outward with `pop_vel = (normal + random_cone) * randf_range(2.2, 4.8)` plus brisk random tumble spin. Gives the immediate `dk-voxel-engine` crunch right where the voxel broke.
     - **Phase 2 — Nozzle Pull (`pop_time <= t < total_time`, total `0.28–0.44 s`, scaled slightly by distance to camera):** Evaluates a smooth quadratic/cubic curve from the pop apex to the live camera-space intake anchor `target = camera.global_transform * Vector3(0.32, -0.26, -0.62)` with accelerating ease-in (`u * u`) and subtle inward spiral/arc offset so chips visibly zip toward the lower-right intake even while the player moves or turns. Over the last 25% of travel, scales smoothly down to `0.0` and hides back into the pool.

2. **Stray Tumbling Crumbs (~25% of carved chips — capped non-collectible `RigidBody3D` pool):**
   - **Cap:** `MAX_CRUMBS := 28` active bodies. If at cap, immediately hide/free or recycle the oldest crumb.
   - **Per-pulse count:** `clampi(roundi(1.0 + dig_radius * 0.65), 1, 4)` crumbs chosen from `removed` materials.
   - **Physics configuration (strictly non-interactive):**
     - `collision_layer = 0` (nothing can collide with, stand on, raycast, or siphon them).
     - `collision_mask = 1` (bounces off terrain and solid rafts only).
     - No `terrain_piece` metadata.
     - Uses `debris.shard_mesh(variant)`, `debris.shard_shape(variant)` (scaled uniformly `0.40–0.65×` on both mesh and shape, smaller than collectible shards), and `debris.shard_material(mat_id)`.
     - `cast_shadow = SHADOW_CASTING_SETTING_OFF`.
   - **Motion & lifetime:** Outward burst along `normal` + upward pop (`force ~3.5–6.0 m/s`) + lively angular velocity (`±10 rad/s`), bouncing and rolling naturally across voxel surfaces for `1.1–1.7 s`, then scaling down smoothly over the final `0.25 s` before cleanup.

3. **Material Dust Puffs & Flood Water Siphon (`GPUParticles3D` with Authored Sprite Pack Textures — No Procedural Noise):**
   - **Textures (authored sprites from `All In 1 Vfx Toolkit v2.1.unitypackage`):** Reuse already-extracted sprites in `game/look/atmosphere/textures/` (`smoke_puff_a.png`, `mist_puff_a.png`, `dust_mote.png`, `cloud_noise_a.png`) and extract curated water/splash/erosion sprites from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (e.g., `Shapes/WaterSplash.png`, `Shapes/Drop.png`, `Trails/WaterStreakHead.png`, and a stylized `Noise/*.png` erosion map if needed) into `game/look/siphon/textures/`—zero procedural noise textures.
   - **Carve Dust (`GPUParticles3D`, `emitting = false`, manual `emit_particle()`):**
     - Uses the existing `game/look/atmosphere/shaders/soft_mist.gdshader` in GPUParticles3D mode (`use_instance_custom = 0.0`, `puff_tex = smoke_puff_a.png`, `noise_tex = cloud_noise_a.png`, `soft_fade_dist = 0.4`, `near_fade_start = 0.35`, `near_fade_end = 0.85`), `amount = 160`, `lifetime = 0.55 s`, gentle upward/outward drift and alpha fade via `ParticleProcessMaterial` color ramp.
     - On each carve pulse, manually emits `4–8` sprite-eroded dust puffs around `at` via `emit_particle(...)` with particle `COLOR` tinted to `debris.material_color(dominant_mat)` (softly lightened so dark materials still read cleanly as dust).
   - **Flood Water Siphon:**
     - Pulls `6–10` stylized water droplets/streaks from the aimed water surface point into the lower-right intake along the same curved pull trajectory using billboarded/velocity-aligned textured quads with the extracted `WaterStreakHead.png` / `Drop.png` sprite (tinted translucent teal/foam-white) inside the homing pool, paired with `4–6` manual `soft_mist.gdshader` splash puffs (`WaterSplash.png` / `mist_puff_a.png` + `cloud_noise_a.png` erosion) at the water surface hit point.

---

### 5.5 Files Touched

- **New:**
  - `game/player/camera_feel.gd` (`class_name CameraFeel extends Node`)
  - `game/look/siphon_vfx.gd` (`class_name SiphonVfx extends Node3D`)
  - `game/look/siphon/textures/` — curated water droplet/streak/splash PNG sprites extracted from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (reusing `smoke_puff_a.png`, `mist_puff_a.png`, `cloud_noise_a.png` already in `game/look/atmosphere/textures/`)
- **Modified:**
  - `game/player/player.tscn` — add `CameraFeel` (`Node`) and `SiphonVfx` (`Node3D`) directly as child nodes of `Player`.
  - `game/player/player.gd` — wire `@onready` `camera_feel` and `siphon_vfx`; expose `look_pitch() -> float`; update `_apply_camera()` to read solely from `camera_feel`; step `camera_feel` in `_physics_process()` and drive Cyclone wind buffet channel; trigger landing, bounce, and discrete/DoT hurt shake; reset `camera_feel` on `die()`.
  - `game/relics/skyhook_recoil_relic.gd` — read unshaken `player.look_pitch()` for the `-45°` downward gate so upward spray recoil kick never cancels consecutive mid-air rocket jumps.
  - `game/player/climb.gd` — strip `cam_pos_offset`, `cam_roll`, `cam_fov_offset`, and `step_camera_feel()`; route all 5 climbing effects (bob/roll, latch dip, lunge lift+FOV, mantle dip, slip/clutch/fail shudder) into `player.camera_feel` and clear channels on release/death.
  - `game/player/siphon_sprayer.gd` — fix `_siphon_flood()` hit point; emit `SiphonVfx` for terrain, fragment, debris collect/loosen, and flood water; trigger `CameraFeel` for siphon pulses, recoil/radius-scaled spray shots, echo rattles, and close blast.
  - `game/materials/material_ids.gd` & `game/ui/system/ui_theme.gd` — hoist `MAT_COLORS` into `Mat.COLORS` + `Mat.color()` so both `UiTheme` and `TerrainDebris.material_color()` share accurate material swatches with zero `world -> ui` dependency.
  - `game/world/terrain_debris.gd` — upgrade `_build_shard_mesh()` to 8–10 plane-sliced flat-faceted chips (`dk-voxel-engine` style); add `shard_shape(index)` and `material_color(material_id)`.
  - `game/behaviours/blast.gd` — call `CameraFeel.shake_at(...)` on `_on_exploded`.
  - `game/run/storm_debris.gd` — call `CameraFeel.shake_at(...)` on `_impact` and direct-hit jolt in `_hit_players`.
  - `game/run/weather.gd` — call `CameraFeel.shake_at(...)` on `_resolve_strike` and direct/pulse shock jolts on affected players.

---

## 6. What's Left to the Builder

- Exact noise frequencies/octaves, spring stiffness/damping constants, and micro-tuning of trauma/kick amplitudes within the documented feel bands during live playtesting in `white_room.tscn` and `main.tscn`.
- Exact curve shape, intake anchor offset, chip scale range, and dust puff alpha/size tuning so the siphon stream feels snappy at both close range (`1–4 m`) and extended relic reach (`10–28 m`).
- Whether the `RigidBody3D` stray crumb pool pre-allocates and freezes inactive bodies or instantiates/frees under the `MAX_CRUMBS = 28` cap (either is fine; reusing pooled bodies or spawning capped bodies with uniform convex shape scaling—note that in Godot/Jolt, `CollisionShape3D` scale should remain uniform or use a scaled `ConvexPolygonShape3D` copy as `TerrainDebris.spawn_floating` already does).
- Clean disposal of top-level pooled `SiphonVfx` nodes and crumbs on `_exit_tree()` (important during `Main.restart()` scene reloads).
