# Siphon Fracture VFX & Unified Camera Feel / Screenshake Manager Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add tactile Hybrid siphon fracture VFX (material-matched homing chips, terrain-bouncing stray crumbs, and sprite-eroded dust/water puffs) and refactor all camera shake/feel—including all five climbing effects plus siphon, spray, world hazards, movement, and damage—into one unified `CameraFeel` manager mounted directly in `player.tscn`.

**Architecture:** Place `CameraFeel` (`game/player/camera_feel.gd`) and `SiphonVfx` (`game/look/siphon_vfx.gd`) directly as child nodes in `game/player/player.tscn` with zero autoloads. `CameraFeel` owns three composed layers (trauma smooth-harmonic shake, critically damped directional/FOV springs, and named sustained pose/shudder channels) plus a static `shake_at()` world broadcast helper; `SiphonVfx` shares upgraded flat-faceted cut shards, convex shapes, triplanar materials, and hoisted material swatches from `TerrainDebris`/`Mat`, pairing a pre-allocated homing `MeshInstance3D` pool, a tightly capped non-interactive `RigidBody3D` crumb pool (`layer = 0, mask = 1`), and `soft_mist.gdshader` `GPUParticles3D` bursts backed by authored `All In 1 Vfx Toolkit` sprites.

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, Jolt Physics, `dk_voxel`, `soft_mist.gdshader`, `All In 1 Vfx Toolkit v2.1.unitypackage` sprites.

**Spec:** [docs/superpowers/specs/2026-12-29-siphon-vfx-and-camera-feel-design.md](../specs/2026-12-29-siphon-vfx-and-camera-feel-design.md)

## Global Constraints

- **No tests allowed (`AGENTS.md`):** Do not create, restore, or run tests, and do not add a `tests/` directory. Verify every task via Godot headless editor parse & class-cache check (`godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`) and targeted grep/contract checks, plus `tools/play/play.sh smoke` at the end.
- **Zero autoloads:** Do not add anything to `[autoload]` in `project.godot`.
- **Direct scene placement (User-Decided):** `CameraFeel` and `SiphonVfx` must be added directly in `game/player/player.tscn`—never dynamically instantiated inside `Player._ready()` or `start()`. Use `get_node_or_null` on `Player` for safe fallback if a script instantiates `Player` bare.
- **No procedural VFX noise textures (User-Decided):** All siphon dust and water VFX use authored sprites already in `game/look/atmosphere/textures/` (`smoke_puff_a.png`, `mist_puff_a.png`, `cloud_noise_a.png`) plus curated water sprites extracted from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage`.
- **Aim follows camera, `SkyhookRecoilRelic` exempted (User-Decided):** `SiphonSprayer` continues reading `player.camera.global_basis` so center crosshair and rays stay aligned; `SkyhookRecoilRelic` reads unshaken `player.look_pitch()` for its `-45°` downward gate.
- **Non-collectible cosmetic crumbs:** Siphon stray crumbs must have `collision_layer = 0`, `collision_mask = 1`, and zero `terrain_piece` metadata so they never block the player, intercept raycasts, or duplicate salvage.
- **Headless safety & scene-reload cleanup:** `SiphonVfx` stays dormant when `DisplayServer.get_name() == "headless"` and frees all `top_level` pooled nodes and stray crumbs cleanly in `_exit_tree()` (for `Main.restart()`).
- **Stage only task files:** Keep commits scoped strictly to each task's listed files.

## Review Focus

1. **Non-collectible crumbs leaking into salvage or raycasts:** Cosmetic stray crumbs must use `collision_layer = 0`, `collision_mask = 1`, and no `terrain_piece` metadata; verify `SiphonSprayer`, `close_blast()`, and player movement cannot interact with them (owned by Task 5).
2. **`Main.restart()` orphan leak of `top_level` VFX nodes:** Because homing shards and stray crumbs run in world space (`top_level = true` or world-parented), `SiphonVfx._exit_tree()` must free every active/pooled node so restarting a run never leaves frozen chips floating in the world (owned by Task 5).
3. **`SkyhookRecoilRelic` broken by upward spray recoil kick:** Mid-air downward rocket-spraying near `-45°` must remain reliable across rapid shots by reading unshaken `player.look_pitch()` instead of `camera.global_basis` (owned by Task 3).
4. **Flood-water siphon spawning inside the camera & underwater aiming:** `_siphon_flood()` must receive the actual aimed water-surface hit point `from + dir * d_water` (or `from + dir * minf(2.5, span)` while submerged), never `player.camera.global_position` (owned by Task 6).
5. **High-fire-rate relics & DoT ticks saturating camera shake:** Rapid `DIG_RATE`/`FIRE_RATE` builds and continuous DoTs (`burning`, `charged`, `NIGHT_WATER`, `SURGE_STEAM`) must respect per-source `min_interval` and `max_trauma` ceilings in `CameraFeel`, and `CameraFeel.reset()` must zero all offsets on death/inactive (owned by Tasks 2, 3, & 6).

---

### Task 1: Shared Material Swatches & Flat-Faceted Shard Mesh Upgrade

**Files:**
- Modify: `game/materials/material_ids.gd`
- Modify: `game/ui/system/ui_theme.gd`
- Modify: `game/world/terrain_debris.gd`

**Interfaces:**
- Consumes: `Mat` constants `0..24` (`game/materials/material_ids.gd`), `VoxelMaterialSet` / `VoxelMaterialDef` (`world.material_set`).
- Produces:
  - `Mat.COLORS: Dictionary` (`int -> Color`, all 25 materials `0..24`).
  - `Mat.color(mat_id: int, fallback: VoxelMaterialDef = null, default_color := Color.WHITE) -> Color`.
  - `TerrainDebris.SHARD_VARIANTS := 10` (plane-sliced low-poly flat-faceted chips normalized to `~0.24–0.32 m` radius).
  - `TerrainDebris.shard_mesh(index: int) -> Mesh` (existing signature, upgraded geometry).
  - `TerrainDebris.shard_shape(index: int) -> Shape3D` (new, returns cached `ConvexPolygonShape3D` for `index`).
  - `TerrainDebris.material_color(material_id: int) -> Color` (new, resolves `inner_material` then delegates to `Mat.color`).

- [ ] **Step 1: Hoist curated material swatches into `Mat` (`game/materials/material_ids.gd`) and delegate from `UiTheme` (`game/ui/system/ui_theme.gd`)**

In `game/materials/material_ids.gd`:
- Move the 25-entry swatch dictionary verbatim from `UiTheme.MAT_COLORS` into `const COLORS := { ... }` on `Mat`.
- Add `static func color(mat_id: int, fallback: VoxelMaterialDef = null, default_color := Color.WHITE) -> Color` returning `COLORS[mat_id]` when present, else `fallback.color_a.lerp(fallback.color_b, 0.5)` when `fallback != null`, else `default_color`.

In `game/ui/system/ui_theme.gd`:
- Replace the inline `MAT_COLORS` literal with `const MAT_COLORS := Mat.COLORS`.
- Update `material_color(mat_id: int, fallback: VoxelMaterialDef = null) -> Color` to return `Mat.color(mat_id, fallback, TEXT_MUTED)`.

- [ ] **Step 2: Upgrade `TerrainDebris` shard meshes and add `shard_shape()` / `material_color()` in `game/world/terrain_debris.gd`**

In `game/world/terrain_debris.gd`:
- Change `const SHARD_VARIANTS := 4` to `const SHARD_VARIANTS := 10`.
- Replace `_build_shard_mesh(variant: int) -> ArrayMesh` with the plane-sliced flat-faceted chip generator ported from `/home/jeremy/Development/Godot/AllKindsOfRendering/dk-voxel-engine/demo/shards/make_shards.gd`:
  - Deterministic seed `rng.seed = hash(["terrain_shard_cut", variant])`.
  - Start from `SphereMesh` (`radial_segments` `5..7`, `rings` `3..4`, `radius = 0.28`, `height = 0.56`).
  - Weld seam/pole duplicate vertices via `snapped(Vector3.ONE * 0.001)` key, apply jitter (`±0.07 m`), aspect squash (`x: 0.8..1.3`, `y: 0.55..1.0`, `z: 0.8..1.3`), and slice with `1..3` random fracture `Plane`s (`d` in `0.08..0.19` m so radius stays in `~0.24–0.32 m`).
  - Commit triangles with `st.set_smooth_group(-1)` and `st.generate_normals()` for crisp flat facets.
- Add `func shard_shape(index: int) -> Shape3D` calling `_ensure_variants()` and returning `_shapes[posmod(index, _shapes.size())]`.
- Add `func material_color(material_id: int) -> Color`: resolve `inner_material` on `world.material_set.materials` (when valid), then return `Mat.color(resolved_id, resolved_def, Color(0.75, 0.72, 0.68))`.

- [ ] **Step 3: Verify parse and swatch wiring**

Run:
```bash
godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"
```
Expected: `PARSE_OK` (zero script or parse errors).

- [ ] **Step 4: Commit**

```bash
git add game/materials/material_ids.gd game/ui/system/ui_theme.gd game/world/terrain_debris.gd
git commit -m "feat(vfx): hoist material swatches to Mat and upgrade TerrainDebris to flat-faceted shards"
```

---

### Task 2: Unified `CameraFeel` Component & Scene Mounting

**Files:**
- Create: `game/player/camera_feel.gd`
- Modify: `game/player/player.tscn`

**Interfaces:**
- Consumes: `Player` group `&"player"` (`is_local`, `state`, `camera`, `camera_feel`).
- Produces (`class_name CameraFeel extends Node`, mounted as `$CameraFeel` in `game/player/player.tscn`):
  - `@export var intensity: float = 1.0` (clamped `>= 0.0`, uniformly scales all three composed layers).
  - Readable outputs updated by `step(dt)`: `pos_offset: Vector3`, `rot_offset: Vector3`, `fov_offset: float`.
  - Methods:
    - `add_trauma(amount: float, source := &"", max_trauma := 1.0, min_interval := 0.0) -> void`
    - `add_kick(pos_vel := Vector3.ZERO, rot_vel := Vector3.ZERO, fov_vel := 0.0, instant_pos := Vector3.ZERO, instant_rot := Vector3.ZERO, instant_fov := 0.0) -> void`
    - `set_channel(id: StringName, pos := Vector3.ZERO, rot := Vector3.ZERO, fov := 0.0) -> void`
    - `clear_channel(id: StringName) -> void`
    - `set_shudder(id: StringName, strength: float, down_bias := 0.0) -> void`
    - `clear_shudder(id: StringName) -> void`
    - `step(dt: float) -> void`
    - `reset() -> void`
    - `static func shake_at(tree: SceneTree, origin: Vector3, max_radius: float, peak_trauma: float, kick_strength := 0.0, source := &"", max_trauma := 1.0) -> void`

- [ ] **Step 1: Create `game/player/camera_feel.gd`**

Implement `class_name CameraFeel extends Node` with the three composed layers from Spec §5.1:
- **Constants:**
  - `TRAUMA_DECAY := 1.65`
  - `MAX_POS := Vector3(0.055, 0.055, 0.02)`
  - `MAX_ROT := Vector3(deg_to_rad(2.4), deg_to_rad(1.8), deg_to_rad(3.6))`
  - `SPRING_STIFFNESS := 210.0`, `SPRING_DAMPING := 24.0` (near-critical recovery)
  - `CHANNEL_SMOOTH := 14.0` (matches old `ClimbController` feel)
- **Layer 1 (Trauma shake):**
  - `_trauma: float` in `[0.0, 1.0]`, `_noise_time: float`, `_source_last: Dictionary` (`StringName -> float` elapsed time).
  - `add_trauma(amount, source, max_trauma, min_interval)`: ignore if `amount <= 0.0`; enforce `min_interval` per non-empty `source`; if `_trauma < ceiling` (where `ceiling = clampf(max_trauma, 0.0, 1.0)`), raise `_trauma = minf(_trauma + amount, ceiling)`.
  - In `step(dt)`: decay `_trauma = maxf(_trauma - TRAUMA_DECAY * dt, 0.0)`, advance `_noise_time += dt`, compute `shake = _trauma * _trauma` and sample smooth continuous prime-frequency multi-harmonic waves (`sin(t*a) * 0.65 + sin(t*b + phase) * 0.35`, zero `randf()` per-frame jitter) for X/Y/Z position and pitch/yaw/roll rotation.
- **Layer 2 (Spring-damped kicks):**
  - Integrate `_kick_pos`/`_kick_pos_vel`, `_kick_rot`/`_kick_rot_vel`, `_kick_fov`/`_kick_fov_vel` with semi-implicit Euler (`accel = -SPRING_STIFFNESS * x - SPRING_DAMPING * v`), clamping `dt` (`minf(dt, 0.05)`) for stability and snapping to zero below epsilon.
  - `add_kick(...)` adds velocity impulses (`pos_vel`, `rot_vel`, `fov_vel`) and optional immediate offsets (`instant_pos`, `instant_rot`, `instant_fov`) so both punchy velocity kicks and direct damped dips (like climbing's `-0.055 m` latch dip) work cleanly.
- **Layer 3 (Named sustained pose & shudder channels):**
  - `_channels: Dictionary` (`StringName -> {pos, rot, fov}`), exponentially blended into `_chan_pos`, `_chan_rot`, `_chan_fov` via `k = 1.0 - exp(-CHANNEL_SMOOTH * dt)`.
  - `_shudders: Dictionary` (`StringName -> {strength, down_bias}`): when non-empty, advance `_shudder_time += dt` and compute high-frequency smooth shudder matching old `ClimbController` (`sin(t*48)*0.015`, `cos(t*37)*0.015`, roll `sin(t*41)*deg_to_rad(1.2)`, minus `absf(sin(t*52))*0.02 * down_bias` on Y), smoothed via `k`.
- **Uniform `intensity` scaling & `reset()`:**
  - `var scale := maxf(intensity, 0.0)` applied uniformly to the summed `pos_offset`, `rot_offset`, and `fov_offset` so `intensity == 0.0` produces exact zeros.
  - `reset()` clears `_trauma`, all spring states, `_channels`, `_shudders`, `_source_last`, and output offsets.
- **Static `shake_at(tree, origin, max_radius, peak_trauma, kick_strength, source, max_trauma)`:**
  - Guard `tree == null or max_radius <= 0.0 or peak_trauma <= 0.0`.
  - Iterate `tree.get_nodes_in_group(&"player")`: for each `Player` with `p.is_local and p.state != Player.DEAD and p.active and p.camera != null and p.camera_feel != null`, compute `d = p.camera.global_position.distance_to(origin)`; if `d < max_radius`, `falloff = pow(1.0 - d / max_radius, 2.0)`, call `p.camera_feel.add_trauma(peak_trauma * falloff, source, max_trauma)`. If `kick_strength > 0.0`, project `(p.camera.global_position - origin).normalized()` into `p.camera.global_basis.inverse()` and call `p.camera_feel.add_kick(local_away * kick_strength * falloff * 12.0)`.

- [ ] **Step 2: Mount `CameraFeel` directly in `game/player/player.tscn`**

In `game/player/player.tscn`:
- Add `[ext_resource type="Script" path="res://game/player/camera_feel.gd" id="camera_feel"]`.
- Add `[node name="CameraFeel" type="Node" parent="."]` with `script = ExtResource("camera_feel")` directly under `Player`.

- [ ] **Step 3: Verify parse cleanly**

Run:
```bash
godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"
```
Expected: `PARSE_OK`.

- [ ] **Step 4: Commit**

```bash
git add game/player/camera_feel.gd game/player/player.tscn
git commit -m "feat(camera): add unified CameraFeel manager directly in player.tscn"
```

---

### Task 3: Refactor Climbing Camera Feel & Wire `Player` Movement/Damage/Wind Shake + `SkyhookRecoilRelic`

**Files:**
- Modify: `game/player/climb.gd`
- Modify: `game/player/player.gd`
- Modify: `game/relics/skyhook_recoil_relic.gd`

**Interfaces:**
- Consumes: `CameraFeel` (`add_trauma`, `add_kick`, `set_channel`, `clear_channel`, `set_shudder`, `clear_shudder`, `step`, `reset`) from Task 2.
- Produces:
  - `Player.camera_feel: CameraFeel` (`@onready` reference to `$CameraFeel`).
  - `Player.look_pitch() -> float` (returns unshaken `_look_pitch`).
  - `ClimbController` with zero camera offset fields (`cam_pos_offset`, `cam_roll`, `cam_fov_offset`, and `step_camera_feel()` removed).

- [ ] **Step 1: Refactor `game/player/climb.gd` to route all 5 climbing effects through `player.camera_feel`**

In `game/player/climb.gd`:
- Remove `cam_pos_offset`, `cam_roll`, `cam_fov_offset`, `_latch_dip`, `_shudder_time`, and `step_camera_feel()`. Keep `_step_dist`, `_lunge_feel`, `_fail_shudder` for timing climb states.
- Add private helpers `_feel() -> CameraFeel` (returns `_player.camera_feel` if valid) and `_clear_feel() -> void` (clears `&"climb_bob"`, `&"climb_lunge"`, `&"climb_mantle"`, `&"climb_shudder"`).
- Route all 5 effects verbatim to Spec §5.2:
  1. **Latch dip:** in `_enter_climb()`, call `feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3(0.0, -0.055, 0.0))`.
  2. **Hand-over-hand bob & roll:** in `step_climb()`, when `_tangent_vel.length() > 0.15`, compute `ph = _step_dist / 0.55 * PI`, `bob_pos = Vector3(sin(ph) * 0.022, sin(ph * 2.0) * 0.032, 0.0)`, `bob_roll = sin(ph) * deg_to_rad(1.5)`, and call `feel.set_channel(&"climb_bob", bob_pos, Vector3(0.0, 0.0, bob_roll))`; otherwise `feel.clear_channel(&"climb_bob")`.
  3. **Lunge lift + FOV kick:** decay `_lunge_feel = maxf(_lunge_feel - dt / LUNGE_DURATION, 0.0)` in `begin_frame(dt, intent)`; when `_lunge_feel > 0.0`, call `feel.set_channel(&"climb_lunge", Vector3.UP * 0.04 * _lunge_feel, Vector3.ZERO, 4.5 * _lunge_feel)`; otherwise `feel.clear_channel(&"climb_lunge")`.
  4. **Mantle crouch dip:** in `step_mantle()`, call `feel.set_channel(&"climb_mantle", Vector3(0.0, -0.08 * (1.0 - smoothstep(0.0, 0.6, clampf(_mantle_t, 0.0, 1.0))), 0.0))`; clear `&"climb_mantle"` when mantle ends/aborts.
  5. **Slip / clutch / fail shudder:** in `begin_frame(dt, intent)` (and after `step_climb` / `try_wall` updates), decay `_fail_shudder = maxf(_fail_shudder - dt, 0.0)`; while `_slip_burst > 0.0 or in_clutch() or _fail_shudder > 0.0`, call `feel.set_shudder(&"climb_shudder", 1.0, 1.0 if _fail_shudder > 0.0 else 0.0)`; otherwise `feel.clear_shudder(&"climb_shudder")`.
- Call `_clear_feel()` in `release()` and `reset_on_death()`.

- [ ] **Step 2: Wire `CameraFeel`, `look_pitch()`, and movement/damage/wind shake in `game/player/player.gd`**

In `game/player/player.gd`:
- Add `@onready var camera_feel: CameraFeel = get_node_or_null(^"CameraFeel") as CameraFeel` and `var _wind_phase := 0.0`.
- Add `func look_pitch() -> float: return _look_pitch`.
- Update `_apply_camera()` to read solely from `camera_feel` (Spec §5.1):
  - `camera.position = Vector3(0.0, EYE_HEIGHT, 0.0) + pos`
  - `camera.rotation = Vector3(_look_pitch + rot.x, rot.y, rot.z)`
  - `camera.fov = BASE_FOV + fov`
- In `die()`: call `if camera_feel != null: camera_feel.reset()` before `_apply_camera()`.
- In `_physics_process(dt)`:
  - When `not active or state == DEAD`: reset `camera_feel` if needed and return.
  - Update Cyclone wind buffet channel from `_active_wind()`: if `wind_len > 4.0`, advance `_wind_phase += dt`, compute `w = clampf((wind_len - 4.0) / 14.0, 0.0, 1.0)`, push `camera_feel.set_channel(&"wind_buffet", Vector3(sin(_wind_phase * 2.7) * 0.012 * w, cos(_wind_phase * 2.1) * 0.008 * w, 0.0), Vector3(0.0, 0.0, sin(_wind_phase * 2.3) * deg_to_rad(0.65) * w))`; else `camera_feel.clear_channel(&"wind_buffet")`.
  - Replace `climb.step_camera_feel(dt)` with `if camera_feel != null: camera_feel.step(dt)` right before `_apply_camera()`.
- In `_on_bounced(source: StringName)`: add shake/FOV kicks per Spec §5.3 (`&"rubber"`, `&"charged_rubber"`, `&"steam"`, `&"blast"`).
- In `_walk(dt)` landing handler (when `drop >= 1.5`): compute `t = clampf((drop - 1.5) / 10.5, 0.0, 1.0)` and `cushion = 0.45 if (mat == Mat.FOAM or mat == Mat.RUBBER) else 1.0`; apply downward dip kick (`instant_pos.y = -lerpf(0.035, 0.15, t) * cushion`), slight pitch-down nod, and trauma (`lerpf(0.10, 0.55, t) * cushion`, `source = &"land"`).
- In `hurt(amount: float)`:
  - If `amount >= 2.0`: discrete flinch—`add_trauma(clampf(0.18 + amount * 0.012, 0.22, 0.65), &"hurt", 0.85, 0.18)` + crisp roll/pitch kick (alternating or random roll sign).
  - Else (`amount < 2.0`): rate-limited DoT micro-tremor—`add_trauma(0.09, &"dot", 0.16, 0.45)`.

- [ ] **Step 3: Exempt `SkyhookRecoilRelic` from shaken pitch (`game/relics/skyhook_recoil_relic.gd`)**

In `game/relics/skyhook_recoil_relic.gd`:
- In `on_shot(shot: Shot)`, compute `var pitch := rad_to_deg(player.look_pitch())` instead of reading `camera.global_basis.z` so upward spray recoil kick never cancels mid-air downward rocket-spray shots near `-45°`.

- [ ] **Step 4: Verify parse and climbing camera cleanup**

Run:
```bash
godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"
rg -n "cam_pos_offset|cam_roll|cam_fov_offset|step_camera_feel" game/player/ || echo "CLIMB_CLEAN"
```
Expected: `PARSE_OK` and `CLIMB_CLEAN`.

- [ ] **Step 5: Commit**

```bash
git add game/player/climb.gd game/player/player.gd game/relics/skyhook_recoil_relic.gd
git commit -m "refactor(camera): move climbing camera feel to CameraFeel and wire player movement/damage shake"
```

---

### Task 4: World Hazard Screenshake Wiring (`Blast`, `StormDebris`, `Weather`)

**Files:**
- Modify: `game/behaviours/blast.gd`
- Modify: `game/run/storm_debris.gd`
- Modify: `game/run/weather.gd`

**Interfaces:**
- Consumes: `CameraFeel.shake_at(...)` and `player.camera_feel.add_trauma(...)` / `add_kick(...)` from Tasks 2 & 3.
- Produces: Distance-attenuated explosion, falling-debris, and lightning-strike screenshake across both `main.tscn` and `white_room.tscn`.

- [ ] **Step 1: Wire explosion shake in `game/behaviours/blast.gd`**

In `Blast._on_exploded(center: Vector3, radius: float, _result: Dictionary)`:
- After computing `r := radius * _radius_scale(center)`, call:
  `CameraFeel.shake_at(city.get_tree(), center, maxf(r * 6.0, 28.0), clampf(0.55 + r * 0.08, 0.55, 1.0), 0.045, &"blast")`

- [ ] **Step 2: Wire storm debris impact & direct-hit shake in `game/run/storm_debris.gd`**

In `StormDebris._impact(at: Vector3, normal: Vector3)`:
- Call `CameraFeel.shake_at(get_tree(), at, 24.0, 0.38, 0.025, &"storm_debris")`.

In `StormDebris._hit_players(at: Vector3)`:
- On a direct hit where `p.state != Player.DEAD and p.is_local and p.camera_feel != null`: call `p.camera_feel.add_trauma(0.45, &"storm_debris_hit", 0.95)` and a sharp directional knockback flinch kick.

- [ ] **Step 3: Wire lightning strike & shock shake in `game/run/weather.gd`**

In `Weather._resolve_strike(at: Vector3, hit: Dictionary)`:
- Right after `strike_resolved.emit(at)`, call `CameraFeel.shake_at(get_tree(), at, 42.0, 0.52, 0.03, &"lightning")`.
- Inside the player loop, when `p.is_local and p.camera_feel != null`:
  - Direct bolt (`d <= BOLT_REACH`): `p.camera_feel.add_trauma(0.55, &"lightning_hit", 1.0)` + sharp roll flinch kick.
  - Conducted floor pulse (`d <= PULSE_REACH and _conducts(floor_s)`): `p.camera_feel.add_trauma(0.35, &"lightning_pulse", 0.85)` + crisp roll flinch kick.

- [ ] **Step 4: Verify parse cleanly**

Run:
```bash
godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"
```
Expected: `PARSE_OK`.

- [ ] **Step 5: Commit**

```bash
git add game/behaviours/blast.gd game/run/storm_debris.gd game/run/weather.gd
git commit -m "feat(camera): wire explosion, storm debris, and lightning screenshake"
```

---

### Task 5: Extract Authored Water Sprites & Build `SiphonVfx` Component

**Files:**
- Create: `game/look/siphon/textures/water_splash.png`
- Create: `game/look/siphon/textures/water_drop.png`
- Create: `game/look/siphon/textures/water_streak.png`
- Create: `game/look/siphon_vfx.gd`
- Modify: `game/player/player.tscn`

**Interfaces:**
- Consumes:
  - `TerrainDebris.shard_mesh(index)`, `shard_shape(index)`, `shard_material(material_id)`, `material_color(material_id)` from Task 1.
  - `game/look/atmosphere/shaders/soft_mist.gdshader`, `game/look/atmosphere/textures/smoke_puff_a.png`, `game/look/atmosphere/textures/cloud_noise_a.png`.
  - `Player` parent (`city`, `camera`, `is_local`).
- Produces (`class_name SiphonVfx extends Node3D`, mounted as `$SiphonVfx` in `game/player/player.tscn`):
  - `emit_carve(at: Vector3, normal: Vector3, removed: Dictionary, radius: float) -> void`
  - `emit_debris_collect(at: Vector3, material_id: int, value: int) -> void`
  - `emit_debris_loosen(at: Vector3, material_id: int) -> void`
  - `emit_water_siphon(at: Vector3, radius: float) -> void`

- [ ] **Step 1: Extract curated water sprites from `All In 1 Vfx Toolkit v2.1.unitypackage`**

Extract three PNG assets from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` into `game/look/siphon/textures/`:
- `Assets/Plugins/AllIn1VfxToolkit/Demo & Assets/Textures/Shapes/WaterSplash.png` -> `game/look/siphon/textures/water_splash.png`
- `Assets/Plugins/AllIn1VfxToolkit/Demo & Assets/Textures/Shapes/Drop.png` -> `game/look/siphon/textures/water_drop.png`
- `Assets/Plugins/AllIn1VfxToolkit/Demo & Assets/Textures/Trails/WaterStreakHead.png` -> `game/look/siphon/textures/water_streak.png`

Verify all three files exist and are valid non-empty PNGs.

- [ ] **Step 2: Create `game/look/siphon_vfx.gd`**

Implement `class_name SiphonVfx extends Node3D` per Spec §5.4:
- **Constants:**
  - `MAX_HOMING := 72`, `MAX_CRUMBS := 28`
  - `INTAKE_LOCAL := Vector3(0.32, -0.26, -0.62)` (camera-space lower-right intake anchor)
  - Preloaded assets: `MIST_SHADER` (`soft_mist.gdshader`), `SMOKE_TEX` (`smoke_puff_a.png`), `NOISE_TEX` (`cloud_noise_a.png`), `WATER_SPLASH_TEX` (`water_splash.png`), `WATER_STREAK_TEX` (`water_streak.png`), `WATER_DROP_TEX` (`water_drop.png`).
- **Headless & lifecycle guards:**
  - In `_ready()`: resolve `_player := get_parent() as Player`. If `DisplayServer.get_name() == "headless"`, set `_headless = true`, `set_process(false)`, return.
  - Pre-allocate the `MAX_HOMING` pool of `MeshInstance3D` nodes (`top_level = true`, `visible = false`, `cast_shadow = SHADOW_CASTING_SETTING_OFF`), build shared water-droplet `QuadMesh` + unshaded billboard/alpha `StandardMaterial3D` (using `water_streak.png` / `water_drop.png`, cool translucent teal/foam tint), and create the two `GPUParticles3D` nodes (`_dust_fx` with `smoke_puff_a.png` + `cloud_noise_a.png`, `_splash_fx` with `water_splash.png` + `cloud_noise_a.png`, both using `soft_mist.gdshader` in `use_instance_custom = 0.0` GPUParticles3D mode, `emitting = false`, `top_level = true`, `soft_fade_dist = 0.4`, `near_fade_start = 0.35`, `near_fade_end = 0.85`).
  - In `_exit_tree()`: free all pooled `MeshInstance3D`s, all active `RigidBody3D` stray crumbs, and `_dust_fx`/`_splash_fx` cleanly (prevents orphans across `Main.restart()`).
- **Homing chip/droplet integration in `_process(dt)`:**
  - Compute live `target = camera.global_transform * INTAKE_LOCAL`.
  - For each active homing entry:
    - Phase 1 (`age < pop_time`, `0.06–0.11 s`): advance `pos += pop_vel * dt`, dampen `pop_vel`, rotate mesh, store `pop_end = pos`.
    - Phase 2 (`age >= pop_time`): compute `u = clampf((age - pop_time) / pull_time, 0.0, 1.0)`, quadratic ease-in `e = u * u`, evaluate curved pull `pos = pop_end.lerp(target, e) + arc_offset * sin(u * PI) * (1.0 - u * 0.5)`. For water droplets, stretch/orient slightly along motion; for solid chips, spin briskly.
    - Scale down smoothly over final 25% (`u > 0.75`) to `0.0`, hide and release back to pool when `u >= 1.0`.
  - Also tick active stray crumbs' lifetime timer: shrink their mesh smoothly over the final `0.25 s`, then `queue_free()` and prune from `_crumbs`.
- **Stray tumbling crumbs (`_spawn_crumb`):**
  - Strictly capped at `MAX_CRUMBS := 28` (evict oldest when full).
  - Create `RigidBody3D` with `top_level = true`, **`collision_layer = 0`**, **`collision_mask = 1`**, NO `terrain_piece` metadata, `mass = 0.8`, `cast_shadow = SHADOW_CASTING_SETTING_OFF`.
  - Uniformly scale shard mesh by `s = randf_range(0.40, 0.65)` and create a scaled copy of `ConvexPolygonShape3D` points (`p * s`, matching `TerrainDebris.spawn_floating` for Jolt convex validity).
  - Apply outward burst velocity along `normal` + upward bias (`3.5–6.0 m/s`) + angular velocity (`±10 rad/s`), lifetime `1.1–1.7 s`.
- **Public emitters:**
  - `emit_carve(at, normal, removed, radius)`: distribute `clampi(roundi(3.0 + radius * 2.4), 4, 14)` homing chips and `clampi(roundi(1.0 + radius * 0.65), 1, 4)` stray crumbs across materials in `removed` proportionally by volume; manually emit `4–8` `_dust_fx` puffs tinted by `debris.material_color(dominant_mat)` (lightly lifted so dark materials stay legible).
  - `emit_debris_collect(at, material_id, value)`: emit `clampi(2 + value, 3, 6)` homing chips of `material_id` + `3–4` tinted dust puffs.
  - `emit_debris_loosen(at, material_id)`: emit `2–3` stray crumbs of `material_id` + `3–4` `_splash_fx` water splash puffs.
  - `emit_water_siphon(at, radius)`: emit `clampi(roundi(5.0 + radius * 1.5), 6, 10)` homing water droplets/streaks from `at` into the intake + `4–6` `_splash_fx` surface splash puffs.

- [ ] **Step 3: Mount `SiphonVfx` directly in `game/player/player.tscn`**

In `game/player/player.tscn`:
- Add `[ext_resource type="Script" path="res://game/look/siphon_vfx.gd" id="siphon_vfx"]`.
- Add `[node name="SiphonVfx" type="Node3D" parent="."]` with `script = ExtResource("siphon_vfx")` directly under `Player`.

- [ ] **Step 4: Verify texture import and script/scene parse**

Run:
```bash
godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"
```
Expected: `PARSE_OK` (Godot imports the 3 PNGs and parses `siphon_vfx.gd` and `player.tscn` cleanly).

- [ ] **Step 5: Commit**

```bash
git add game/look/siphon/textures/ game/look/siphon_vfx.gd game/player/player.tscn
git commit -m "feat(vfx): add Hybrid SiphonVfx component with authored pack sprites in player.tscn"
```

---

### Task 6: Wire `SiphonSprayer` VFX & Screenshake + End-to-End Verification

**Files:**
- Modify: `game/player/player.gd`
- Modify: `game/player/siphon_sprayer.gd`

**Interfaces:**
- Consumes: `CameraFeel` (`add_trauma`, `add_kick`) from Task 2, `SiphonVfx` (`emit_carve`, `emit_debris_collect`, `emit_debris_loosen`, `emit_water_siphon`) from Task 5.
- Produces: Complete end-to-end siphon VFX + siphon/spray screenshake wired across all targets and relics.

- [ ] **Step 1: Expose `siphon_vfx` on `Player` (`game/player/player.gd`)**

In `game/player/player.gd`:
- Add `@onready var siphon_vfx: SiphonVfx = get_node_or_null(^"SiphonVfx") as SiphonVfx`.

- [ ] **Step 2: Fix `_siphon_flood()` hit point and wire `SiphonVfx` + `CameraFeel` in `game/player/siphon_sprayer.gd`**

In `game/player/siphon_sprayer.gd`:
- **Flood target point fix:** in `siphon_once()`, when calling `_siphon_flood`, compute:
  `var water_pt := from + dir * d_water if d_water <= span else from + dir * minf(2.5, span)`
  and pass `water_pt` into `_siphon_flood(water_pt)`. Update `_siphon_flood(point: Vector3)` to pass `point` to `_finish_pulse(&"water", point, ...)` and emit `player.siphon_vfx.emit_water_siphon(point, dig_radius())` + `player.camera_feel.add_trauma(0.08, &"siphon_water", 0.16, 0.10)`.
- **Terrain & fragment siphon:** pass surface normal (`terrain.normal` / `phys.normal`) into `_store_dig(source, point, normal, st, res)`:
  - When `res` changed and volume > 0:
    - Call `player.siphon_vfx.emit_carve(point, normal, removed, dig_radius())` if `player.siphon_vfx != null`.
    - Call `player.camera_feel.add_trauma(0.13 + clampf((dig_radius() - 1.0) * 0.035, 0.0, 0.14), &"siphon", 0.34, 0.07)` and a subtle forward/inward tug kick (`instant_pos = Vector3(0.0, 0.0, -0.012)`).
- **Debris siphon (`_siphon_debris`):**
  - On `_requires_second_siphon(piece)` (first-click loosen on water): call `player.siphon_vfx.emit_debris_loosen(point, mat)` and `player.camera_feel.add_trauma(0.08, &"siphon", 0.25, 0.07)`.
  - On collect (right before `piece.queue_free()`): call `player.siphon_vfx.emit_debris_collect(piece.global_position, mat, piece_value)` and `player.camera_feel.add_trauma(0.12, &"siphon", 0.25, 0.07)` + tiny inward tug kick.
- **Spray shot (`spray_once`) & echoes (`_step_echoes`):**
  - Add helper `_apply_spray_feel(shot: Shot, scale := 1.0) -> void`:
    - `var power := clampf((shot.recoil / 0.6) * 0.55 + (shot.radius / 0.75) * 0.45, 0.5, 3.2)`
    - Trauma: `clampf((0.10 + 0.10 * power) * scale, 0.04, 0.46)` with `source = &"spray"`, `max_trauma = clampf(0.28 + 0.12 * power, 0.28, 0.68)`, `min_interval = 0.05`.
    - Directional kickback: local `+Z` backward kick (`lerpf(0.015, 0.055, clampf((power - 0.5) / 2.7, 0.0, 1.0)) * scale`), upward pitch kick (`deg_to_rad(lerpf(0.5, 2.8, ...)) * scale`), slight random roll sign (`±deg_to_rad(0.4..1.4) * scale`).
  - Call `_apply_spray_feel(shot, 1.0)` in `spray_once()`, and `_apply_spray_feel(entry.shot as Shot, 0.3)` when firing echoes in `_step_echoes()`.
- **Close blast (`close_blast`):**
  - Call `player.camera_feel.add_trauma(0.28, &"close_blast", 0.45)` + kick (`instant_pos = Vector3(0.0, 0.0, 0.03)`, `instant_rot = Vector3(deg_to_rad(1.2), 0.0, 0.0)`).

- [ ] **Step 3: Run full headless parse check and live `tools/play/play.sh smoke` verification**

Run:
```bash
godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"
tools/play/play.sh smoke
```
Expected: `PARSE_OK`, and `tools/play/play.sh smoke` prints `PLAY DONE ... 0 failed` with zero engine errors or watchdog anomalies.

- [ ] **Step 4: Commit**

```bash
git add game/player/player.gd game/player/siphon_sprayer.gd
git commit -m "feat(sprayer): wire Hybrid SiphonVfx and siphon/spray CameraFeel feedback"
```
