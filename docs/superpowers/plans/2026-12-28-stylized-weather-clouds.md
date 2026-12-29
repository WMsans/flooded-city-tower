# Stylized Modular Weather & Cloud System Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the bare `ProceduralSkyMaterial`, flat cardboard `FrontSky` strips, and placeholder night weather visuals with a modular *Breath of the Wild* / *PEAK* stylized cloud and sky system, *Wind Waker*-inspired curling wind ribbons, and shelter-aware local night storm FX for all 8 weather fronts.

**Architecture:** A lean `shader_type sky` backdrop renders the stylized sky gradient, sun/moon discs, twinkling stars, and lightning flash illumination, while ambient clouds, all 8 incoming front formations, *Wind Waker* wind ribbons, and local night FX are built as independent modular Godot `Node3D` / `MeshInstance3D` / `GPUParticles3D` pieces with individual `.gdshader` files orchestrated by a central `WeatherRig`. Sculpted 3D cloud and crisp ribbon shaders run in the transparent pass after `CelEffect` using `render_mode depth_draw_always;` + alpha `discard` to prevent overlapping face flashing, anchored to `Vector3(cam.x, flood.level, cam.z)` at radius `2350–2850 m` outside the `~2176 m` far skyline, with `flood_material.tres` at `render_priority = -14` so ocean water never chops horizon fronts or erases local storm FX.

**Tech Stack:** Godot 4.8 (Forward+), GDScript, GLSL-style `.gdshader`, `GPUParticles3D`, `ArrayMesh` procedural geometry, `ImageTexture` shelter height-grid.

**Spec:** [2026-12-28-stylized-weather-clouds-design.md](../specs/2026-12-28-stylized-weather-clouds-design.md)

## Global Constraints

- **No tests are allowed in this repository (`AGENTS.md`).** Do not create, restore, or run tests, and do not add a `tests/` directory. Verify each task by rebuilding Godot's class cache / headless scene boot with zero script or shader errors, and visually inspect the finished system in Godot (`tools/play/play.sh` and/or Creative Mode `F1`).
- **No edits to `addons/dk_voxel/`.** All water render-priority work stays in `game/look/flood_material.tres` (`render_priority = -14`) and `game/look/underwater.gd`.
- **No external addons/plugins and no gameplay/balance changes.** Weather damage, squall timers, chemistry ticks, wind force, debris hardness rules, lightning targeting, `Sight.reach`, and flood rise stay unchanged.
- **Exact rendering contract from the spec:**
  - Sky-layer anchor: `Vector3(cam.x, flood.level, cam.z)` (never Camera-Y); horizontal radii `2350–2850 m`; overhead decks at `y = flood.level + 480..900 m`; `cast_shadow = OFF`; `render_mode fog_disabled;` with explicit `fog_color` / `fog_blend` uniforms.
  - Render priorities (back → front): `-14` `Flood`, `-12` ambient clouds, `-10` front cloud banks/mist walls, `-8` horizon curtains/debris streaks/heat bands, `-6` high sky wind ribbons, `0` existing transparents (`VoxelFlames`, `Landmarks` smoke, `Pickup` wisps), `1..4` local night storm FX.
  - `render_mode depth_draw_always;` + alpha `discard` on sculpted 3D cloud & crisp ribbon shaders (`cloud_puff`, `thunder_anvil`, `frost_cloud`, `debris_cloud`, `surge_wall`, `wind_ribbon`); `depth_draw_never` on soft translucent curtains/mist/streaks (`rain_curtain`, `heat_dome`, `fog_bank`, `surge_steam`, `heat_shimmer`, `rain_streak`, `snow_flake`, `rain_splash`).
  - Waterline clip (`world_y >= flood.level`) on all horizon & local FX; `WeatherRig` hides sky-layer & local FX while `city.underwater.is_underwater()` is true; skips GPU node creation in headless mode (`DisplayServer.get_name() == "headless"`).
  - Visual altitude scaling: local FX follow `weather.body_strength_at(cam_y)` (`0.55× → 1.0×`); `Fog`'s `fog_sky_affect` couples directly to effective fog density (up to `0.85`).
  - Two-front pairing azimuth slots: `-26°` (slot 0) and `+26°` (slot 1) around `-weather.heading`.
  - Hold the 64 fps `DynamicResolution` budget under paired squalls.

## Review Focus

- **Looking down from high altitude (`290 m` Beacon Spire) at midday/dusk:** Horizon storm bases sit squarely on `y = flood.level` at `r = 2350–2650 m` with no floating gap and no bottom slice overwritten by `Flood`, while towers and islands silhouette cleanly in front. (Verified in Task 1, Task 4, Task 9.)
- **Rotating the camera across overlapping 3D cloud lobes and wind ribbons:** `depth_draw_always` + alpha `discard` prevents any triangle sort-flashing across cloud clusters, anvils, shelves, and *Wind Waker* curls. (Verified in Task 3, Task 6, Task 9.)
- **Ducking under a player-built roof overhang or behind a leeward windbreak wall during a squall:** Rain and snow visibly continue falling outside the roof edge while staying dry inside (`WeatherShelter` height-grid), and *Wind Waker* ribbons visibly calm behind leeward walls without hard popping. (Verified in Task 2, Task 5, Task 6, Task 9.)
- **Diving underwater and surfacing during an active `Fog` + `Thunderstorm` night:** `WeatherRig` hides clouds/FX while submerged, and `FloodUnderwater` restores both `fog_density` and `fog_sky_affect` cleanly on surfacing. (Verified in Task 1, Task 4, Task 8, Task 9.)
- **Paired nights (`Thunderstorm + Cyclone`, `Heatwave + Storm Debris`, `Cold Snap + Surge`) and `restart()` (`F5`/restart action):** Side-by-side `±26°` midday silhouettes never overlap, blended `CelEffect` lighting keeps terrain multi-banded and emissives crisp, and `weather.clear()` leaves zero leaked nodes, fog, or flash state. (Verified in Task 1, Task 4, Task 7, Task 9.)

---

### Task 1: Stylized Sky Backdrop, Water Render Priority, Underwater Fog Hook & Storm Lighting Sync

**Files:**
- Create: `game/look/sky_backdrop.gdshader`
- Modify: `game/world/city_world.tscn:28-59`
- Modify: `game/look/flood_material.tres:8`
- Modify: `game/look/underwater.gd:21-38`
- Modify: `game/look/sky.gd:1-261`

**Interfaces:**
- Consumes: `CelEffect.set_look()`, `FloodUnderwater.set_air_fog_color()`, `FloodUnderwater.set_air_fog_density()`, `Weather.visible()`, `Weather.tonight` (and optional `weather.rig` once Task 4 adds it, duck-typed via `weather.get(&"rig")` so Task 1 works cleanly before Task 4).
- Produces:
  - `game/look/sky_backdrop.gdshader` uniforms: `sky_top_color`, `sky_horizon_color`, `ground_bottom_color`, `ground_horizon_color`, `sun_color`, `sun_energy`, `moon_color`, `moon_energy`, `overcast`, `star_visibility`, `sky_flash`, `sky_flash_color`, `horizon_tint`, `horizon_tint_weight`, `upwind_dir`.
  - `FloodUnderwater.set_air_fog_sky_affect(v: float) -> void`.
  - `Sky.apply_cycle(phase: int, progress: float) -> void` applying optional `WeatherLightingOffset` (duck-typed dict/object from `weather.rig.lighting_offset()` when present) to Sun/Moon energy, ambient light, `sky_backdrop` uniforms, `Flood` water `sky_color`/`sky_horizon_color`, `air_fog_color`, and `CelEffect.set_look()`.

- [ ] **Step 1: Create `game/look/sky_backdrop.gdshader`**

Write a lean `shader_type sky;` shader with zero clouds:
- Upper hemisphere: crisp smooth-stepped *BotW*/*PEAK* gradient from `sky_horizon_color` to `sky_top_color`, tinted lightly toward `horizon_tint` along the horizon band (`upwind_dir` bias weighted by `horizon_tint_weight`), darkened/desaturated cleanly by `overcast` (`0..1`).
- Lower hemisphere: smooth gradient from `ground_horizon_color` to `ground_bottom_color`.
- Crisp stylized **Sun disc** aligned to `LIGHT0_DIRECTION` (sharp cel edge at ~`2.2°` angular radius + soft warm corona scaled by `sun_energy * (1.0 - overcast * 0.75)`).
- Crisp stylized **Moon disc** aligned to `LIGHT1_DIRECTION` (sharp pale disc at ~`1.9°` angular radius + cool halo scaled by `moon_energy * (1.0 - overcast * 0.7)`).
- **Twinkling starfield** in the upper hemisphere via fast 3D cell-hash over `EYEDIR`, masked by `star_visibility * (1.0 - overcast * 0.92)` and fading near the horizon.
- **Lightning flash boost:** additive `sky_flash_color * sky_flash` across the upper sky dome.

- [ ] **Step 2: Swap `ProceduralSkyMaterial` in `game/world/city_world.tscn` and update `game/look/flood_material.tres`**

In `game/world/city_world.tscn`:
- Add `[ext_resource type="Shader" path="res://game/look/sky_backdrop.gdshader" id="sky_shader"]`.
- Replace `[sub_resource type="ProceduralSkyMaterial" id="skymat"]` with `[sub_resource type="ShaderMaterial" id="skymat"]` referencing `shader = ExtResource("sky_shader")` and initialized with Noon defaults matching `sky.gd`'s Noon keyframe (`sky_top_color`, `sky_horizon_color`, `ground_bottom_color`, `ground_horizon_color`).

In `game/look/flood_material.tres`:
- Change `render_priority = 0` to `render_priority = -14`.

- [ ] **Step 3: Add `set_air_fog_sky_affect(v: float)` to `game/look/underwater.gd`**

Add right after `set_air_fog_density`:
```gdscript
## Updates above-water fog_sky_affect without clobbering underwater fog while submerged.
func set_air_fog_sky_affect(v: float) -> void:
	_set_air(&"fog_sky_affect", clampf(v, 0.0, 1.0))
```
Verify `VoxelUnderwater.FOG_FIELDS` already contains `&"fog_sky_affect"` (it does: line 18 of `addons/dk_voxel/water/voxel_underwater.gd`), so `_switch(true/false)` automatically saves and restores it across dives.

- [ ] **Step 4: Update `game/look/sky.gd` to drive `sky_backdrop.gdshader` and storm lighting/cel overrides**

Update `apply_cycle(phase: int, progress: float)` in `game/look/sky.gd`:
- Remove the `ProceduralSkyMaterial` cast and `FrontSky.TINT` reference (replacing `FrontSky` dependency so Task 4 can cleanly delete `front_sky.gd`).
- Query optional storm lighting state from `weather.get(&"rig")` if present (`overcast`, `dir_energy_scale`, `ambient_tint`, `ambient_tint_weight`, `ambient_energy_scale`, `fog_tint`, `fog_tint_weight`, `cel_shadow_tint`, `cel_highlight_tint`, `cel_tint_weight`, `cel_lum_gain_mul`, `cel_output_scale_mul`, `horizon_tint`, `horizon_tint_weight`, `sky_flash`, `sky_flash_color`). Default to neutral identity values when `rig` is null.
- Apply `dir_energy_scale` to `city.sun.light_energy` and `city.moon.light_energy`; blend `sky_flash` briefly into `env.ambient_light_energy` (capped so emissives still read) and `sky_backdrop` `sky_flash`.
- Blend `ambient_tint` into `env.ambient_light_color`, `fog_tint` into air fog color (`city.underwater.set_air_fog_color`), and `cel_shadow_tint`/`cel_highlight_tint`/`cel_lum_gain_mul`/`cel_output_scale_mul` into `_cel.set_look(...)`, clamping `lum_gain` (`[0.8, 3.6]`) and `output_scale` (`[0.28, 1.25]`) so terrain cel bands never collapse to one flat band.
- Push all `sky_backdrop.gdshader` uniforms when `env.sky.sky_material is ShaderMaterial` (compute `star_visibility` smoothly from `u` in twilight/night: `smoothstep(1.35, 1.95, u) * (1.0 - smoothstep(2.85, 2.98, u))`, and `upwind_dir = -weather.heading` when `weather != null`).
- Push overcast/tinted `sky_color` and `sky_horizon_color` (including `sky_flash`) into `city.flood.material` so ocean reflections match the stormy sky.

- [ ] **Step 5: Verify headless boot & shader parse**

Run:
```bash
godot --headless --path . --editor --quit && godot --headless --path . --quit-after 3
```
Expected: Zero `SCRIPT ERROR`, zero `ERROR:` shader/resource load failures for `city_world.tscn`, `sky.gd`, `sky_backdrop.gdshader`, `underwater.gd`, or `flood_material.tres`.

- [ ] **Step 6: Commit**

```bash
git add game/look/sky_backdrop.gdshader game/world/city_world.tscn game/look/flood_material.tres game/look/underwater.gd game/look/sky.gd
git commit -m "feat(weather): stylized sky backdrop, water render priority, and storm cel lighting plumbing"
```

---

### Task 2: Weather Context, Base Front Piece, Shelter Height-Grid Probe & Procedural Stylized Meshes

**Files:**
- Create: `game/look/weather/weather_context.gd`
- Create: `game/look/weather/weather_front_piece.gd`
- Create: `game/look/weather/weather_shelter.gd`
- Create: `game/look/weather/cloud_meshes.gd`

**Interfaces:**
- Consumes: `CityWorld`, `VoxelWorld.raycast()`, `WindCone.sheltered()`, `Weather` read-only state.
- Produces:
  - `class_name WeatherLightingOffset extends RefCounted`: fields `overcast := 0.0`, `dir_energy_scale := 1.0`, `ambient_tint := Color.WHITE`, `ambient_tint_weight := 0.0`, `ambient_energy_scale := 1.0`, `fog_tint := Color.WHITE`, `fog_tint_weight := 0.0`, `cel_shadow_tint := Color.WHITE`, `cel_highlight_tint := Color.WHITE`, `cel_tint_weight := 0.0`, `cel_lum_gain_mul := 1.0`, `cel_output_scale_mul := 1.0`, `horizon_tint := Color.WHITE`, `horizon_tint_weight := 0.0`, `cloud_clear := 0.0`, `fog_density_add := 0.0`, `fog_sky_affect := 0.0`; static `blend(offsets: Array[WeatherLightingOffset]) -> WeatherLightingOffset`.
  - `class_name WeatherContext extends RefCounted`: fields `city: CityWorld`, `weather: Weather`, `clock: RunClock`, `cam_pos: Vector3`, `cam_forward: Vector3`, `flood_level: float`, `heading: Vector3`, `upwind_dir: Vector3`, `sun_dir: Vector3`, `moon_dir: Vector3`, `light_dir: Vector3`, `sky_luminance: float`, `fog_color: Color`, `fog_blend: float`, `approach: float`, `ramp: float`, `squall_phase: StringName`, `squall_intensity: float`, `altitude_visual: float` (`body_strength_at(cam_pos.y)`, `0.55..1.0`), `altitude_force: float` (`strength_at(cam_pos.y)`, `0.1..1.0`), `underwater: bool`, `shelter: WeatherShelter`, `time: float`, `dt: float`.
  - `class_name WeatherFrontPiece extends Node3D`: `var front_id: StringName`, `var slot_index := 0`, `var slot_count := 1`, `var rig: Node`; virtual methods `setup(ctx: WeatherContext) -> void`, `update_state(ctx: WeatherContext) -> void`, `lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset`, `on_strike_warned(at: Vector3) -> void`, `on_strike_resolved(at: Vector3) -> void`; helper `slot_direction(upwind_dir: Vector3) -> Vector3` (returns `upwind_dir` when `slot_count == 1`, or rotated `±26°` around `Vector3.UP` when `slot_count == 2`).
  - `class_name WeatherShelter extends RefCounted`: constants `GRID_SIZE := 9`, `CELL_STEP := 4.0`, `ROOF_RAY := 28.0`, `UPDATE_HZ := 12.0`; properties `roofed: bool`, `roof_y: float`, `leeward: bool`, `roof_cover: float` (`0..1` smoothed), `wind_cover: float` (`0..1` smoothed), `grid_origin_xz: Vector2`, `grid_span: float`, `roof_height_tex: ImageTexture` (`FORMAT_RF`, `9×9` storing world roof Y per cell or `1e5` when open sky); methods `update(city: CityWorld, pos: Vector3, heading: Vector3, dt: float) -> void` and `is_point_sheltered_wind(city: CityWorld, at: Vector3, heading: Vector3) -> bool`.
  - `class_name CloudMeshes extends RefCounted`: static procedural `ArrayMesh` builders:
    - `make_cumulus_cluster(seed_id: int, lobe_count := 7, width := 180.0, height := 75.0) -> ArrayMesh` (overlapping icosphere/UV-sphere lobes with **unified smoothed outward normals** computed from cluster center + per-lobe blend so cel lighting forms clean pillowy bands with no seam creases, plus `UV.y` normalized bottom-to-top `0..1` for base fade).
    - `make_thunder_anvil(width := 900.0, height := 680.0) -> ArrayMesh` (wide flat rain-base + towering central column + wide overhanging flat anvil crown, smoothed outward normals + `UV.y` height factor + `COLOR.r` internal core mask for sheet-lightning pulses).
    - `make_storm_shelf(seed_id: int, width := 820.0, height := 320.0, jaggedness := 0.35) -> ArrayMesh` (angular faceted heavy storm bank for `Storm Debris` and `Cold Snap`/`Surge` walls).
    - `make_horizon_arc_curtain(radius: float, arc_rad: float, height: float, cols := 24) -> ArrayMesh` (curved cylindrical arc band facing inward toward origin with `UV` `[0..1, 0..1]` bottom-to-top, sitting strictly at `y >= 0`).
    - `make_wind_ribbon(length := 12.0, width := 0.45, segments := 28) -> ArrayMesh` (tapered ribbon strip along `-Z` with `UV.x` `0..1` head-to-tail and `UV.y` `0..1` across width, ready for vertex sine/spiral curl in `wind_ribbon.gdshader`).

- [ ] **Step 1: Implement `game/look/weather/weather_context.gd`**

Create `WeatherLightingOffset` and `WeatherContext` with the exact fields above. In `WeatherLightingOffset.blend(offsets)`:
- Take max of `overcast`, `cloud_clear`, `fog_density_add`, `fog_sky_affect`.
- Multiply `dir_energy_scale`, `ambient_energy_scale`, `cel_lum_gain_mul`, `cel_output_scale_mul` and clamp safely (`dir_energy_scale >= 0.35`, `cel_lum_gain_mul in [0.85, 1.4]`, `cel_output_scale_mul in [0.75, 1.25]`).
- Weighted-average `ambient_tint`, `fog_tint`, `cel_shadow_tint`, `cel_highlight_tint`, and `horizon_tint` by their weights (taking max weight capped at `0.85`).

- [ ] **Step 2: Implement `game/look/weather/weather_shelter.gd`**

Implement `WeatherShelter`:
- Initialize an `Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RF)` filled with `100000.0` and wrap it in `ImageTexture.create_from_image(...)` (nearest/linear filtering disabled mipmaps).
- In `update(city, pos, heading, dt)`:
  - Every `1.0 / UPDATE_HZ` s (budgeted at ~9 rays per tick rolling across the `9×9` grid + 1 immediate center roof ray + 1 `WindCone.sheltered` check so CPU cost stays < 0.05 ms/frame), cast upward `city.world.raycast(cell_world + Vector3.UP * 0.5, Vector3.UP, ROOF_RAY)` for the updated cells, write hit `position.y` (or `100000.0` if open sky) into the `RF` image, and call `roof_height_tex.update(img)`.
  - Smooth `roof_cover` toward `1.0 if roofed else 0.0` at rate `6.0 * dt` and `wind_cover` toward `1.0 if leeward else 0.0` at rate `5.0 * dt`.
  - Keep `grid_origin_xz` snapped to `CELL_STEP` around `Vector2(pos.x, pos.z)` (resetting shifted cells cleanly or re-sampling shifted ring).

- [ ] **Step 3: Implement `game/look/weather/weather_front_piece.gd`**

Create `WeatherFrontPiece` with the virtual API, `slot_direction(upwind_dir)` (`±26°` when `slot_count == 2`), and a helper `apply_sky_common(mat: ShaderMaterial, ctx: WeatherContext) -> void` that pushes standard uniforms (`light_dir`, `sky_luminance`, `fog_color`, `fog_blend`, `approach`, `squall_intensity`).

- [ ] **Step 4: Implement `game/look/weather/cloud_meshes.gd`**

Implement all 5 static procedural `ArrayMesh` generators using `SurfaceTool` / `ArrayMesh` with deterministic `RandomNumberGenerator` seeding, clean outward normals (blending sphere lobe normal 45% + cluster-radial normal 55% for pillowy *BotW*/*PEAK* cel lighting with zero hard seams), and strict `y >= 0.0` local bottom anchoring on horizon/curtain meshes so placing them at `flood.level` never dips below the ocean.

- [ ] **Step 5: Verify headless class-cache rebuild & script load**

Run:
```bash
godot --headless --path . --editor --quit && godot --headless --path . --quit-after 2
```
Expected: Zero `SCRIPT ERROR` or `ERROR:` lines.

- [ ] **Step 6: Commit**

```bash
git add game/look/weather/weather_context.gd game/look/weather/weather_front_piece.gd game/look/weather/weather_shelter.gd game/look/weather/cloud_meshes.gd
git commit -m "feat(weather): add weather context, shelter height-grid probe, front base class, and procedural cloud meshes"
```

---

### Task 3: Ambient Stylized Clouds & Reusable *Wind Waker* Curl Ribbons

**Files:**
- Create: `game/look/weather/shaders/cloud_puff.gdshader`
- Create: `game/look/weather/ambient_clouds.gd`
- Create: `game/look/weather/shaders/wind_ribbon.gdshader`
- Create: `game/look/weather/wind_ribbons.gd`

**Interfaces:**
- Consumes: `CloudMeshes.make_cumulus_cluster()`, `CloudMeshes.make_wind_ribbon()`, `WeatherContext`, `WeatherShelter`.
- Produces:
  - `class_name AmbientClouds extends Node3D`: `update_state(ctx: WeatherContext, overcast: float, cloud_clear: float) -> void`.
  - `class_name WindRibbons extends Node3D`: `@export var sky_mode := false`, `configure(max_count: int, length: float, width: float, radius: float, render_prio: int) -> void`, `update_state(ctx: WeatherContext, rate: float, speed: float, opacity: float, tint: Color, curl_strength: float) -> void`.

- [ ] **Step 1: Create `game/look/weather/shaders/cloud_puff.gdshader`**

Write a `shader_type spatial; render_mode unshaded, cull_back, depth_draw_always, fog_disabled;` shader:
- Uniforms: `lit_color : source_color`, `mid_color : source_color`, `shadow_color : source_color`, `rim_color : source_color`, `light_dir`, `sky_luminance`, `overcast`, `opacity`, `fog_color : source_color`, `fog_blend`.
- Vertex: subtle slow billowing puff wobble along `NORMAL` driven by `TIME` + `NODE_POSITION_WORLD`.
- Fragment:
  - Compute `ndl = dot(normalize(NORMAL), normalize(light_dir))` and 3-step *BotW*/*PEAK* cel ramp (`smoothstep` narrow transitions around `-0.15` and `0.35`) mixing `shadow_color → mid_color → lit_color`.
  - Add crisp backlit rim highlight (`pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.5) * max(dot(-VIEW, light_dir), 0.0)`) in `rim_color`.
  - Darken/desaturate smoothly with `overcast` and multiply by `max(sky_luminance, 0.16)` so clouds naturally transition through golden dusk into moonlit night.
  - Stylized cel edge alpha dissolve near `UV.y < 0.14` and when `opacity < 1.0`, with **`if (alpha < 0.25) discard;`** so `depth_draw_always` never flashes overlapping cloud lobes!
  - Mix final `ALBEDO` toward `fog_color` by `fog_blend`.

- [ ] **Step 2: Create `game/look/weather/ambient_clouds.gd`**

Build `AmbientClouds`:
- Spawns `16` individual modular `MeshInstance3D` cloud-cluster nodes (`CloudMeshes.make_cumulus_cluster(i, ...)`), each with its own `ShaderMaterial` instance (or shared base + per-instance drift/tint variation) at `render_priority = -12`, `cast_shadow = OFF`.
- Distributes them around a wide sky ring (`radius = 2650–2850 m`, heights `y = 480..860 m` above root) and anchors `global_position = Vector3(ctx.cam_pos.x, ctx.flood_level, ctx.cam_pos.z)`.
- Each frame: rotates/drifts individual cloud clusters slowly along `ctx.heading` (faster when wind is active), scales opacity & cluster puffiness up slightly with `overcast` while thinning/fading out cleanly with `cloud_clear` (for `Heatwave`), and updates sun/moon/dusk/night colors from `ctx`.

- [ ] **Step 3: Create `game/look/weather/shaders/wind_ribbon.gdshader`**

Write the signature ***Wind Waker* wind ribbon** shader (`shader_type spatial; render_mode unshaded, cull_disabled, depth_draw_always, fog_disabled;` for sky mode or normal fog for local mode — make `fog_blend` uniform control sky-mode fog, or provide a `local_fog` toggle; actually keeping `fog_disabled` on sky ribbons and normal fog via two tiny `.gdshader` variants or one clean shader with explicit `fog_blend` keeps it simple!):
- Uniforms: `ribbon_color : source_color`, `progress : hint_range(0.0, 1.0)`, `curl_strength`, `wave_amp`, `wave_freq`, `opacity`, `flood_y`, `clip_waterline : hint_range(0.0, 1.0)`.
- Vertex:
  - Given `UV.x` (`0` = tail, `1` = head) along `-Z`: displace `VERTEX.y` and `VERTEX.x` by a compound sine wave (`sin(UV.x * wave_freq - progress * 8.0) * wave_amp`) PLUS a **tight loop-de-loop spiral curl** concentrated near the ribbon's head/tail (`curl_strength * smoothstep(0.65, 1.0, UV.x)` forming a classic *Wind Waker* coil!).
  - Pass `world_y` as a `varying float`.
- Fragment:
  - If `clip_waterline > 0.5 && world_y < flood_y`: `discard;`.
  - Sliding window mask along `UV.x` driven by `progress` (`head` leads, `tail` follows cleanly from `0 → 1` across the ribbon's lifetime) multiplied by width taper `1.0 - abs(UV.y * 2.0 - 1.0)`.
  - **Hard toon `step()` alpha cutout** (`float mask = step(0.32, shape * opacity); if (mask < 0.5) discard;`) for razor-sharp, crisp vector-like *Wind Waker* wind lines with zero blurry smoke edges and zero depth flashing!

- [ ] **Step 4: Create `game/look/weather/wind_ribbons.gd`**

Build `WindRibbons`:
- Pools `max_count` individual modular ribbon `MeshInstance3D` nodes using `CloudMeshes.make_wind_ribbon(...)` (each with its own `ShaderMaterial` so each ribbon animates its own `progress`, `curl_strength`, scale, and lifetime!).
- **Sky mode (`sky_mode = true`):** Spawns huge sweeping sky ribbons (`length = 380–620 m`, `width = 18–32 m`, `render_priority = -6`) arcing high across `r = 2350 m`, `y = flood.level + 160..680 m` aligned with `ctx.heading`.
- **Local mode (`sky_mode = false`):** Spawns crisp sweeping ribbons (`length = 7–15 m`, `width = 0.22–0.42 m`, `render_priority = 2`) in a `26 m` cylinder around `ctx.cam_pos`, aligned to `ctx.heading` (with subtle organic `±12°` yaw/pitch flutter), advancing smoothly downwind during their `0.7–1.4 s` lifetime.
  - **Leeward shelter check:** Before spawning a local ribbon at `spawn_pos`, test `ctx.shelter.is_point_sheltered_wind(ctx.city, spawn_pos, ctx.heading)` — if sheltered, skip or fade heavily (`opacity *= 0.12`), and fade ribbons near the player smoothly by `1.0 - ctx.shelter.wind_cover * 0.85` so leeward pockets stay visibly calm while gusts whip past the windbreak wall!
  - Always passes `flood_y = ctx.flood_level` and `clip_waterline = 1.0` in local mode so ribbons never clip under the sea.

- [ ] **Step 5: Verify headless load & shader parse**

Run:
```bash
godot --headless --path . --editor --quit && godot --headless --path . --quit-after 2
```
Expected: Zero `SCRIPT ERROR` or shader compilation errors.

- [ ] **Step 6: Commit**

```bash
git add game/look/weather/shaders/cloud_puff.gdshader game/look/weather/ambient_clouds.gd game/look/weather/shaders/wind_ribbon.gdshader game/look/weather/wind_ribbons.gd
git commit -m "feat(weather): add modular stylized ambient clouds and Wind Waker wind ribbons"
```

---

### Task 4: `WeatherRig` Orchestrator & `weather.gd` Decoupling

**Files:**
- Create: `game/look/weather/weather_rig.gd`
- Modify: `game/run/weather.gd:1-631`
- Modify: `game/main.gd:20-35` (verify/preserve wiring)
- Delete: `game/look/front_sky.gd` (and `game/look/front_sky.gd.uid` if present)

**Interfaces:**
- Consumes: `Weather`, `RunClock`, `CityWorld`, `FloodUnderwater`, `WeatherContext`, `WeatherLightingOffset`, `WeatherShelter`, `WeatherFrontPiece`, `AmbientClouds`, `WindRibbons`.
- Produces:
  - `class_name WeatherRig extends Node3D`:
    - `var weather: Weather`, `var city: CityWorld`, `var clock: RunClock`
    - `static var FRONT_BUILDERS := {}` (maps `StringName` front ID → `Callable` returning a new `WeatherFrontPiece`; populated as Tasks 5–8 add fronts)
    - `func lighting_offset() -> Dictionary` (consumed by `sky.gd`: returns aggregated `overcast`, `dir_energy_scale`, `ambient_tint`, `ambient_tint_weight`, `ambient_energy_scale`, `fog_tint`, `fog_tint_weight`, `cel_shadow_tint`, `cel_highlight_tint`, `cel_tint_weight`, `cel_lum_gain_mul`, `cel_output_scale_mul`, `horizon_tint`, `horizon_tint_weight`, `sky_flash`, `sky_flash_color`)
    - `func pulse_flash(strength: float, color := Color(0.82, 0.90, 1.0)) -> void` (called by `ThunderFront` on lightning bolts)
    - `func clear() -> void` (frees active front pieces, resets flash & visual fog cleanly)
  - `Weather` additions:
    - `signal strike_resolved(at: Vector3)`
    - `var rig: WeatherRig`
    - `func is_surge_scalding(p: Player) -> bool`

- [ ] **Step 1: Implement `game/look/weather/weather_rig.gd`**

Build `WeatherRig`:
- Guard `_ready()` when `DisplayServer.get_name() == "headless"` (keep `lighting_offset()` returning neutral defaults and skip creating GPU child nodes).
- Create child `AmbientClouds` and child ambient daytime `WindRibbons` (`sky_mode = false`, small pool `10`, sparse gentle wisps from midday onward when no `&"wind"` front is active).
- Maintain `_pieces: Dictionary` (`front_id -> WeatherFrontPiece`) synced whenever `weather.tonight` changes: free removed fronts, instantiate new fronts via `FRONT_BUILDERS.get(id)` (gracefully ignoring unregistered IDs), assign `slot_index` / `slot_count` / `rig = self`, call `setup(ctx)`.
- Connect `weather.strike_warned` and `weather.strike_resolved` and forward to every active piece's `on_strike_warned(at)` / `on_strike_resolved(at)`.
- Each `_process(dt)`:
  - Compute `approach`:
    - `DAY`: `0.0` for `p < 0.5`, else `lerpf(0.15, 0.45, (p - 0.5) * 2.0)`
    - `DUSK`: `lerpf(0.45, 1.0, p)`
    - `NIGHT`: `1.0`
    - `DAWN`: decay smoothly toward `0.0` over `3.0 s`
  - Compute smoothed `squall_intensity` (`0.35` lull → `0.65` telegraph → `1.0` squall, lerped at `3.0 * dt` so visuals breathe smoothly).
  - Decay `_sky_flash` exponentially (`exp(-10.0 * dt)`).
  - Update `WeatherShelter` around active camera/local player.
  - Check `underwater := city.underwater != null and city.underwater.is_underwater()`; set `visible = not underwater` so neither sky clouds nor local storm FX ever draw over underwater murk.
  - Build `WeatherContext`, update every active `WeatherFrontPiece`, blend their `WeatherLightingOffset`s, update `AmbientClouds` with blended `overcast` & `cloud_clear`, and drive `city.underwater.set_air_fog_density(_base_fog + blended.fog_density_add)` and `city.underwater.set_air_fog_sky_affect(blended.fog_sky_affect)`.
- On `clear()` and `_exit_tree()`: free all front pieces, reset `_sky_flash = 0.0`, restore `_base_fog` and `set_air_fog_sky_affect(0.0)`.

- [ ] **Step 2: Decouple `game/run/weather.gd` and retire `game/look/front_sky.gd`**

In `game/run/weather.gd`:
- Add `signal strike_resolved(at: Vector3)` and `var rig: WeatherRig`.
- In `_ready()`: replace `FrontSky.new()` with `WeatherRig.new()` (`rig.name = &"WeatherRig"`, `rig.weather = self`, `rig.city = city`, `rig.clock = clock`, `add_child(rig)`).
- In `clear()` and `_exit_tree()`: call `rig.clear()` if valid; restore `city.underwater.set_air_fog_density(_fog)` and `city.underwater.set_air_fog_sky_affect(0.0)`.
- In `_world_wide()`: keep `Sight.reach = FOG_SIGHT / s if fog else INF` intact; remove `city.underwater.set_air_fog_density(...)` (now owned by `WeatherRig` / `FogFront` with smooth dusk ramp!).
- Remove old placeholder visual methods & fields: `_streaks`, `_steam_puffs`, `_tell_wind()`, `_make_streaks()`, `_make_steam()`, `_crackle()`, `_bolt()`.
- In `_surge_steam()`: rename or keep damage loop clean, add `func is_surge_scalding(p: Player) -> bool` returning the exact condition (`active() and tonight.has(&"surge") and squall() == &"squall"` + `above in [0, SURGE_BAND]` + roof raycast hit), and apply `p.hurt(...)` using it (zero particle code in `weather.gd`).
- In `_resolve_strike()`: emit `strike_resolved.emit(at)` right where `_bolt(at)` used to run!

Delete `game/look/front_sky.gd` (and `game/look/front_sky.gd.uid` if it exists). Verify nothing else references `FrontSky` via grep (`grep -rn "FrontSky" game/`).

- [ ] **Step 3: Verify headless boot & `main.tscn` load**

Run:
```bash
godot --headless --path . --editor --quit && godot --headless --path . --quit-after 3
```
Expected: Zero `SCRIPT ERROR`, zero missing class/identifier errors for `FrontSky`, `WeatherRig`, or `Weather`.

- [ ] **Step 4: Commit**

```bash
git add -A game/look/weather/weather_rig.gd game/run/weather.gd game/look/front_sky.gd game/look/front_sky.gd.uid
git commit -m "feat(weather): add WeatherRig orchestrator and decouple visuals from weather.gd"
```

---

### Task 5: Downpour (`rain`) & Cyclone (`wind`) Front Pieces

**Files:**
- Create: `game/look/weather/shaders/rain_curtain.gdshader`
- Create: `game/look/weather/shaders/rain_streak.gdshader`
- Create: `game/look/weather/shaders/rain_splash.gdshader`
- Create: `game/look/weather/fronts/rain_front.gd`
- Create: `game/look/weather/fronts/wind_front.gd`
- Modify: `game/look/weather/weather_rig.gd` (register `&"rain"` and `&"wind"` in `FRONT_BUILDERS`)

**Interfaces:**
- Consumes: `WeatherFrontPiece`, `WeatherContext`, `WeatherShelter`, `CloudMeshes`, `WindRibbons`.
- Produces:
  - `class_name RainFront extends WeatherFrontPiece` (also exposes static/reusable local rain rig helper `attach_local_rain(parent: Node3D) -> Node3D` or instantiable `LocalRain` helper so `ThunderFront` in Task 6 cleanly reuses local rain streaks + splashes without duplicating shaders!).
  - `class_name WindFront extends WeatherFrontPiece`.

- [ ] **Step 1: Create Downpour shaders (`rain_curtain.gdshader`, `rain_streak.gdshader`, `rain_splash.gdshader`)**

- `rain_curtain.gdshader` (`unshaded, cull_disabled, depth_draw_never, fog_disabled`): slanted scrolling cel-banded vertical rain shafts hanging from horizon cloud deck to `y = 0` (`flood.level`), softly tapered at horizontal edges (`UV.x`) and top (`UV.y`), blended by `fog_blend`.
- `rain_streak.gdshader` (`unshaded, cull_disabled, depth_draw_never`): crisp elongated slanted rain streaks tilted along `wind_dir`; in fragment/vertex reads `roof_height_tex` (`grid_origin_xz`, `grid_span`, `cam_pos`) and **discards any pixel whose `world_y < sampled_roof_y` OR `world_y < flood_y`**! This guarantees rain visibly curtains right outside a player's roof overhang while staying bone-dry indoors!
- `rain_splash.gdshader` (`unshaded, cull_disabled, depth_draw_never`): crisp expanding white cel ring (`smoothstep` ring band growing over `COLOR.a` lifetime) popping on sky-facing roofs and water surfaces.

- [ ] **Step 2: Implement `game/look/weather/fronts/rain_front.gd`**

- **Sky piece (horizon → overhead):**
  - Wide flat-bottomed dark slate-blue nimbus cloud deck built from 4–5 wide flattened `CloudMeshes.make_cumulus_cluster` nodes (`cloud_puff.gdshader`, deep slate palette, `render_priority = -10`) + curved `CloudMeshes.make_horizon_arc_curtain` (`rain_curtain.gdshader`, `render_priority = -8`) dropping straight to `flood.level`.
  - Advances smoothly from upwind slot (`r = 2500 m`) at midday to overhead overcast cloud cover as `ctx.approach → 1.0`.
- **Local FX piece (reusable for `ThunderFront`):**
  - `GPUParticles3D` (`render_priority = 1`, `amount = 420`, camera-following `28 × 18 × 28 m` box) emitting slanted rain quads (`rain_streak.gdshader`), scaled by `ctx.ramp * ctx.altitude_visual * lerpf(0.55, 1.0, ctx.squall_intensity)`.
  - Lightweight splash-ring emitter (`render_priority = 1`, `32` pooled rings or `GPUParticles3D`) sampling 3–4 downward sky-facing hits per tick around the player (hitting roofs or `flood.level`, skipping sheltered under-roof spots) and spawning crisp white splash rings.
- **`lighting_offset(ctx)`:** Overcast up to `0.65 * ctx.ramp`, subtle cool slate ambient/cel shadow tint, mild directional dimming (`0.72`).

- [ ] **Step 3: Implement `game/look/weather/fronts/wind_front.gd`**

- **Sky piece (horizon → overhead):**
  - Stretched sheared/hooked cloud streaks (`CloudMeshes.make_cumulus_cluster` scaled flat and windswept, ochre-cream/dusty palette, `render_priority = -10`) + a sky-mode `WindRibbons` instance (`sky_mode = true`, `18` huge arcing *Wind Waker* ribbons racing across the upwind sky in `ctx.heading` at `render_priority = -6`, visible immediately at midday!).
- **Local FX piece (*Wind Waker* Cinema):**
  - Local `WindRibbons` instance (`sky_mode = false`, pool `42`, `render_priority = 2`) driving sweeping stark-white/pale-cream curved curl ribbons:
    - Lull: moderate steady sweeping ribbons (`rate ~ 10/s`, `speed ~ 18 m/s`).
    - Telegraph (`2 s` warning): sharp anticipatory surge (`rate ~ 24/s`, `speed ~ 28 m/s`, brighter opacity) warning the gale is about to hit!
    - Squall: full cinema (`rate ~ 38/s`, `speed ~ 40 m/s`, high `curl_strength`), visibly parting/calming behind leeward walls via `WeatherShelter`.
  - Subtle airborne dust/spray mote `GPUParticles3D` (`render_priority = 1`, `amount = 90`, leeward-attenuated).
- **`lighting_offset(ctx)`:** Light dusty-ochre horizon/ambient warmth (`overcast = 0.25 * ctx.ramp`), keeping crisp directional wind-blown clarity.

- [ ] **Step 4: Register `&"rain"` and `&"wind"` in `game/look/weather/weather_rig.gd` and verify**

Register both builders in `WeatherRig.FRONT_BUILDERS`.
Run:
```bash
godot --headless --path . --editor --quit && godot --headless --path . --quit-after 3
```
Expected: Zero errors.

- [ ] **Step 5: Commit**

```bash
git add game/look/weather/shaders/rain_curtain.gdshader game/look/weather/shaders/rain_streak.gdshader game/look/weather/shaders/rain_splash.gdshader game/look/weather/fronts/rain_front.gd game/look/weather/fronts/wind_front.gd game/look/weather/weather_rig.gd
git commit -m "feat(weather): add Downpour and Wind Waker Cyclone front pieces"
```

---

### Task 6: Thunderstorm (`thunder`) & Cold Snap (`cold`) Front Pieces

**Files:**
- Create: `game/look/weather/shaders/thunder_anvil.gdshader`
- Create: `game/look/weather/shaders/lightning_bolt.gdshader`
- Create: `game/look/weather/lightning_bolt.gd`
- Create: `game/look/weather/fronts/thunder_front.gd`
- Create: `game/look/weather/shaders/frost_cloud.gdshader`
- Create: `game/look/weather/shaders/snow_flake.gdshader`
- Create: `game/look/weather/fronts/cold_front.gd`
- Modify: `game/look/weather/weather_rig.gd` (register `&"thunder"` and `&"cold"`)

**Interfaces:**
- Consumes: `WeatherFrontPiece`, `WeatherContext`, `CloudMeshes`, `RainFront` local rain helper, `WeatherRig.pulse_flash()`.
- Produces:
  - `class_name LightningBolt extends Node3D`: static `spawn_bolt(parent: Node3D, at: Vector3) -> void` (jagged branching cel lightning bolt from `at + Vector3.UP * 140.0` to `at`, fading over `0.24 s`), static `spawn_telegraph(parent: Node3D, at: Vector3, duration: float) -> void` (tall rising jagged electric-blue static arcs + crackle sparks for the `2.0 s` warning).
  - `class_name ThunderFront extends WeatherFrontPiece`.
  - `class_name ColdFront extends WeatherFrontPiece`.

- [ ] **Step 1: Create Thunderstorm shaders & `lightning_bolt.gd`**

- `thunder_anvil.gdshader` (`unshaded, cull_back, depth_draw_always, fog_disabled`): deep storm-violet/indigo 3-band cel shading with bright silver-lavender top rim, crisp `discard` cutoff, plus a **`sheet_flash` uniform** (modulated by `COLOR.r` core mask + scrolling noise) that makes internal violet-white sheet lightning pulse dramatically inside the towering anvil even at midday!
- `lightning_bolt.gdshader` (`unshaded, cull_disabled, depth_draw_never`): HDR emissive cyan-white core (`> 1.8` luminance so bloom pops cleanly) with crisp electric-blue outer edge and `fade` uniform.
- `lightning_bolt.gd`:
  - `spawn_bolt(parent, at)`: builds a procedural camera-facing/crossed ribbon `ArrayMesh` (`render_priority = 4`) with 10–14 jagged main trunk segments + 2–4 angular forked branches, auto-frees after `0.24 s` with rapid brightness taper.
  - `spawn_telegraph(parent, at, duration)`: spawns a vertical bundle of 3–4 flickering jagged electric-blue arc strips rising `6 m` above `at` + crisp spark `GPUParticles3D` (`render_priority = 3`) that intensify across `duration` (`2.0 s`) and free cleanly on timeout.

- [ ] **Step 2: Implement `game/look/weather/fronts/thunder_front.gd`**

- **Sky piece:** Towering sculpted `CloudMeshes.make_thunder_anvil` (`thunder_anvil.gdshader`, `render_priority = -10`) over a dark rain-curtain foot (`rain_curtain.gdshader`, `render_priority = -8`), pulsing periodic internal sheet-lightning flashes on a seeded irregular timer (visible from midday onward!). Advances overhead as a dark oppressive storm ceiling at Dusk/Night.
- **Local FX:**
  - `on_strike_warned(at)`: calls `LightningBolt.spawn_telegraph(self, at, Weather.STRIKE_TELEGRAPH)`.
  - `on_strike_resolved(at)`: calls `LightningBolt.spawn_bolt(self, at)` and `rig.pulse_flash(0.95, Color(0.78, 0.86, 1.0))` so the whole sky, clouds, water, and ambient light flash for a beat!
  - Reuses `RainFront`'s local rain streak + splash rig (since Thunderstorm bundles Downpour).
- **`lighting_offset(ctx)`:** Strong overcast (`0.85 * ctx.ramp`), storm-violet cel shadow tint, dimmed directional energy (`0.55`) with compensated `cel_lum_gain_mul` (`1.18`) so cel bands stay crisp.

- [ ] **Step 3: Create Cold Snap shaders & `cold_front.gd`**

- `frost_cloud.gdshader` (`unshaded, cull_back, depth_draw_always, fog_disabled`): billowing pale glacial-cyan & snow-white cel cloud bank with crisp luminous icy rim and clean `discard` edge.
- `snow_flake.gdshader` (`unshaded, cull_disabled, depth_draw_never`): crisp stylized diamond/hexagonal cel snowflakes + directional frost-veil streaks, sampling `WeatherShelter`'s `roof_height_tex` (`world_y < sampled_roof_y` or `world_y < flood_y` discards!) so snow visibly swirls outside shelters without falling through ceilings.
- `cold_front.gd`:
  - *Sky piece:* Wide billowing glacial cloud wall (`CloudMeshes.make_storm_shelf` + `make_cumulus_cluster`, `frost_cloud.gdshader`, `render_priority = -10`) with pale diagonal snow-veil curtains (`rain_curtain.gdshader` tinted icy white-cyan, `render_priority = -8`) sweeping down to `flood.level`.
  - *Local FX:* Two `GPUParticles3D` layers (`render_priority = 2`): dense drifting stylized snowflakes (`amount = 380`, scaled by `altitude_visual` & squall) + swirling translucent **blizzard whiteout frost-sheets** (`amount = 48`, strongly attenuated by `max(roof_cover, wind_cover)` so windbreaks and roofs visibly calm the blizzard!).
  - *`lighting_offset(ctx)`*: Overcast `0.55 * ctx.ramp`, crisp glacial blue-white `cel_shadow_tint` / `cel_highlight_tint` and pale cyan fog tint.

- [ ] **Step 4: Register `&"thunder"` and `&"cold"` in `game/look/weather/weather_rig.gd` and verify**

Run:
```bash
godot --headless --path . --editor --quit && godot --headless --path . --quit-after 3
```
Expected: Zero errors.

- [ ] **Step 5: Commit**

```bash
git add game/look/weather/shaders/thunder_anvil.gdshader game/look/weather/shaders/lightning_bolt.gdshader game/look/weather/lightning_bolt.gd game/look/weather/fronts/thunder_front.gd game/look/weather/shaders/frost_cloud.gdshader game/look/weather/shaders/snow_flake.gdshader game/look/weather/fronts/cold_front.gd game/look/weather/weather_rig.gd
git commit -m "feat(weather): add Thunderstorm and Cold Snap front pieces"
```

---

### Task 7: Heatwave (`heat`) & Storm Debris (`debris`) Front Pieces + `storm_debris.gd` Visual Upgrade

**Files:**
- Create: `game/look/weather/shaders/heat_dome.gdshader`
- Create: `game/look/weather/shaders/heat_shimmer.gdshader`
- Create: `game/look/weather/fronts/heat_front.gd`
- Create: `game/look/weather/shaders/debris_cloud.gdshader`
- Create: `game/look/weather/shaders/debris_telegraph.gdshader`
- Create: `game/look/weather/fronts/debris_front.gd`
- Modify: `game/run/storm_debris.gd:122-177`
- Modify: `game/look/weather/weather_rig.gd` (register `&"heat"` and `&"debris"`)

**Interfaces:**
- Consumes: `WeatherFrontPiece`, `WeatherContext`, `CloudMeshes`, `StormDebris`.
- Produces:
  - `class_name HeatFront extends WeatherFrontPiece`.
  - `class_name DebrisFront extends WeatherFrontPiece` + static visual builders `make_debris_chunk(rng: RandomNumberGenerator) -> MeshInstance3D`, `make_telegraph_ring() -> MeshInstance3D`, `update_telegraph_ring(ring: MeshInstance3D, progress: float) -> void`, `spawn_impact_burst(parent: Node3D, at: Vector3, normal: Vector3) -> void` consumed by `StormDebris`.

- [ ] **Step 1: Create Heatwave shaders & `heat_front.gd`**

- `heat_dome.gdshader` (`unshaded, cull_disabled, depth_draw_never, fog_disabled`): wide shimmering burnt-orange / blistering ochre horizon mirage band with animated concentric heat-halo rings and wavy vertical distortion lines pulsing noticeably faster during flares.
- `heat_shimmer.gdshader` (`unshaded, cull_disabled, depth_draw_never`): subtle wavy vertical translucent ochre-amber heat-shimmer ribbons rising off dry surfaces (`world_y >= flood_y`).
- `heat_front.gd`:
  - *Sky piece:* Wide horizon mirage arc (`CloudMeshes.make_horizon_arc_curtain`, `heat_dome.gdshader`, `render_priority = -8`) + high wispy scorched-amber streaks; sets `cloud_clear = 0.85 * ctx.approach` so `AmbientClouds` evaporate into a stark parched sky!
  - *Local FX:* Rising heat-shimmer cards `GPUParticles3D` (`render_priority = 1`, `amount = 40`) + drifting glowing orange-gold ash/ember motes `GPUParticles3D` (`render_priority = 2`, `amount = 110`), spiking sharply during blistering thermal flares (`squall == &"squall"`).
  - *`lighting_offset(ctx)`*: Zero overcast (`0.0`), shifts `ambient_tint`, `fog_tint`, `cel_shadow_tint` (warm terracotta), and `cel_highlight_tint` (blistering golden ochre) strongly as `ctx.ramp` rises, brightening `cel_output_scale_mul` (`1.0 → 1.22`) during squall flares so Heatwave nights feel unmistakably baking rather than cool moonlit blue!

- [ ] **Step 2: Create Storm Debris shaders & `debris_front.gd`**

- `debris_cloud.gdshader` (`unshaded, cull_back, depth_draw_always, fog_disabled`): heavy bruised slate-amber / burnt-charcoal angular faceted cel shading with crisp `discard` edge.
- `debris_telegraph.gdshader` (`unshaded, cull_disabled, depth_draw_never`): high-contrast stylized landing ring driven by `progress` (`0..1` over `1.2 s` countdown): bold dark outer boundary + bright amber-red shrinking inner ring that snaps tight right before impact!
- `debris_front.gd`:
  - *Sky piece:* Bruised rough-faceted storm-shelf cluster (`CloudMeshes.make_storm_shelf`, `debris_cloud.gdshader`, `render_priority = -10`) + slanted dark falling debris-streak curtain (`rain_curtain.gdshader` tinted dark charcoal-amber with thicker intermittent streak bands, `render_priority = -8`).
  - *Static builders for `storm_debris.gd`:*
    - `make_debris_chunk(rng)`: procedural irregular faceted rubble/concrete/steel shard `ArrayMesh` (non-box polyhedron with sharp cel-friendly flat facets) + subtle falling motion-streak quad tail behind it (`render_priority = 2`).
    - `make_telegraph_ring()`: flat ground-hugging quad (`1.5 × 1.5 m`, `debris_telegraph.gdshader`, `render_priority = 2`) oriented to surface `normal`.
    - `spawn_impact_burst(parent, at, normal)`: one-shot crisp cel dust/shard `GPUParticles3D` burst that auto-frees after `0.7 s`.
  - *`lighting_offset(ctx)`*: Overcast `0.60 * ctx.ramp`, bruised slate-amber ambient & cel shadow tint.

- [ ] **Step 3: Upgrade visuals in `game/run/storm_debris.gd` (zero gameplay changes)**

In `game/run/storm_debris.gd`:
- Update `_make_shadow(at, normal)` to call `DebrisFront.make_telegraph_ring()` oriented smoothly to `normal` (offset `+normal * 0.04`).
- In `_physics_process(dt)`: pass `1.0 - clampf(float(piece.left) / TELEGRAPH, 0.0, 1.0)` into `DebrisFront.update_telegraph_ring(piece.shadow, ...)` during telegraph, and spin falling `piece.mesh` organically around a seeded tumble axis (`mesh.rotate_object_local(...)`) as it drops!
- Update `_begin_fall(piece)` to call `DebrisFront.make_debris_chunk(_rng)`.
- In `_impact(at, normal)`: call `DebrisFront.spawn_impact_burst(self, at, normal)` (guarded by `DisplayServer.get_name() != "headless"`).
- Leave all spawn rates, surface raycasts, damage (`HIT`), knockback (`KNOCKBACK`), and hardness 1–5 breach logic 100% untouched.

- [ ] **Step 4: Register `&"heat"` and `&"debris"` in `game/look/weather/weather_rig.gd` and verify**

Run:
```bash
godot --headless --path . --editor --quit && godot --headless --path . --quit-after 3
```
Expected: Zero errors.

- [ ] **Step 5: Commit**

```bash
git add game/look/weather/shaders/heat_dome.gdshader game/look/weather/shaders/heat_shimmer.gdshader game/look/weather/fronts/heat_front.gd game/look/weather/shaders/debris_cloud.gdshader game/look/weather/shaders/debris_telegraph.gdshader game/look/weather/fronts/debris_front.gd game/run/storm_debris.gd game/look/weather/weather_rig.gd
git commit -m "feat(weather): add Heatwave and Storm Debris front pieces and upgrade falling debris VFX"
```

---

### Task 8: Surge (`surge`) & Fog (`fog`) Front Pieces

**Files:**
- Create: `game/look/weather/shaders/surge_wall.gdshader`
- Create: `game/look/weather/shaders/surge_steam.gdshader`
- Create: `game/look/weather/fronts/surge_front.gd`
- Create: `game/look/weather/shaders/fog_bank.gdshader`
- Create: `game/look/weather/fronts/fog_front.gd`
- Modify: `game/look/weather/weather_rig.gd` (register `&"surge"` and `&"fog"`)

**Interfaces:**
- Consumes: `WeatherFrontPiece`, `WeatherContext`, `CloudMeshes`, `Weather.is_surge_scalding(p)`, `Weather.FOG`.
- Produces:
  - `class_name SurgeFront extends WeatherFrontPiece`.
  - `class_name FogFront extends WeatherFrontPiece`.

- [ ] **Step 1: Create Surge shaders & `surge_front.gd`**

- `surge_wall.gdshader` (`unshaded, cull_back, depth_draw_always, fog_disabled`): churning deep-teal rolling squall/sea-mist bank hugging `y = 0` (`flood.level`) with animated undulating crest, dark-teal underbelly, and eerie glowing turquoise-amber foam rim along the horizon.
- `surge_steam.gdshader` (`unshaded, cull_disabled, depth_draw_never`): plump billboarded cel-shaded dark charcoal-red smoke puffs rimmed in glowing scalding orange (`> 1.3` HDR edge) with rising ember flecks — visually unmistakable against bright clean white safe Steam Geysers!
- `surge_front.gd`:
  - *Sky piece:* Low wide churning `CloudMeshes.make_storm_shelf` + rolling cloud clusters (`surge_wall.gdshader`, `render_priority = -10`) anchored squarely at `y = flood.level` on the upwind horizon, sweeping closer/wider during Dusk/Night.
  - *Local FX:*
    - Per-player `GPUParticles3D` (`surge_steam.gdshader`, `render_priority = 3`, `amount = 48`) positioned round each player and `emitting = ctx.weather.is_surge_scalding(p)` — boiling upward cleanly whenever trapped in a low roofed hollow during a Surge squall.
    - Low waterline sea-spray mist `GPUParticles3D` (`render_priority = 1`, `amount = 64`) skimming `flood.level + 0.5..6.0 m` around the camera when close to the rising sea.
  - *`lighting_offset(ctx)`*: Overcast `0.45 * ctx.ramp`, subtle deep-teal horizon/fog and shadow undertone.

- [ ] **Step 2: Create Fog shader & `fog_front.gd`**

- `fog_bank.gdshader` (`unshaded, cull_disabled, depth_draw_never, fog_disabled`): layered soft banded pale mist strata (`render_priority = -10`) advancing low across the horizon, color-synced to `ctx.fog_color` so it seamlessly joins the `Environment` fog.
- `fog_front.gd`:
  - *Sky piece:* Two stacked curved mist-wall strata (`CloudMeshes.make_horizon_arc_curtain`, `fog_bank.gdshader`, `render_priority = -10`) advancing across the horizon from midday into Dusk.
  - *Local FX:* Soft drifting stylized local mist-wisp `GPUParticles3D` (`render_priority = 1`, `amount = 56`, clipped to `world_y >= flood.level`) drifting lazily through the air around the player without obscuring HDR fire/lightning beacons.
  - *`lighting_offset(ctx)`*:
    - Computes effective fog strength `eff = ctx.ramp * ctx.altitude_force` (using `strength_at(high)` across players, matching `Weather.FOG * s` scaled smoothly by `weather.ramp()` across Dusk!).
    - Sets `fog_density_add = Weather.FOG * eff` and **`fog_sky_affect = clampf(eff * 1.15, 0.0, 0.85)`** (coupled directly to effective fog density so low-altitude fog never turns the sky solid white over a clear city, while high-altitude Fog smoothly swallows the horizon and sky!).
    - Sets `overcast = 0.5 * ctx.ramp`, pale mist `fog_tint`.

- [ ] **Step 3: Register `&"surge"` and `&"fog"` in `game/look/weather/weather_rig.gd` and verify**

Confirm all 8 front IDs in `Weather.FRONTS` (`&"cold"`, `&"debris"`, `&"wind"`, `&"surge"`, `&"thunder"`, `&"heat"`, `&"rain"`, `&"fog"`) are registered in `WeatherRig.FRONT_BUILDERS`.
Run:
```bash
godot --headless --path . --editor --quit && godot --headless --path . --quit-after 3
```
Expected: Zero errors.

- [ ] **Step 4: Commit**

```bash
git add game/look/weather/shaders/surge_wall.gdshader game/look/weather/shaders/surge_steam.gdshader game/look/weather/fronts/surge_front.gd game/look/weather/shaders/fog_bank.gdshader game/look/weather/fronts/fog_front.gd game/look/weather/weather_rig.gd
git commit -m "feat(weather): add Surge and Fog front pieces completing all 8 modular fronts"
```

---

### Task 9: Live Visual Inspection, Shelter/Underwater Verification & Shader Polish

**Files:**
- Modify (as needed for visual polish): `game/look/sky_backdrop.gdshader`, `game/look/weather/shaders/*.gdshader`, `game/look/weather/fronts/*.gd`, `game/look/weather/ambient_clouds.gd`, `game/look/weather/wind_ribbons.gd`

**Interfaces:**
- Consumes: All tasks 1–8 + existing `tools/play/play.sh` screenshot runner and Creative Mode (`F1`, `[`/`]`, `"Tonight"` toggles).
- Produces: Visually verified, color-tuned, artifact-free stylized weather & cloud system across all 8 fronts, 2-front pairings, shelter states, high-altitude look-down, and underwater dives.

- [ ] **Step 1: Capture live renderer screenshots across all 8 fronts, pairings, shelter, high altitude & underwater**

Write a temporary throwaway script under `/tmp/` or a scratch play script run with `tools/play/play.sh` (removed after inspection; never placed in `tests/`) that renders the real city and captures screenshots for:
1. Clear morning (`DAY 0.2`) — sky backdrop, sun disc, ambient *BotW*/*PEAK* clouds, coastal breeze wisps.
2. Midday horizon forecast (`DAY 0.65`) facing upwind (`-weather.heading`) for **all 8 fronts individually** (`thunder`, `wind`, `cold`, `rain`, `heat`, `debris`, `surge`, `fog`) + 2 key pairings (`thunder + wind`, `debris + surge`).
3. High-altitude look-down (`y = 260 m`) during `surge` and `rain` midday/dusk — confirming horizon storm walls sit squarely on `flood.level` with zero floating gap and zero chopped bottom.
4. Night squalls (`NIGHT 0.45`) for `wind` (*Wind Waker* curl ribbons), `thunder` (branching bolt + sky flash + rain), `cold` (blizzard snow), `heat` (ochre cel lighting flare), `debris` (faceted tumbling chunks + shrinking telegraph rings), `surge` (dark-red ember steam in roofed hollow), and `fog` (sky-blended mist).
5. Shelter check — player standing under a built roof overhang during `rain`/`cold` squall and behind a leeward wall during `wind` squall.
6. Underwater dive + surface during `fog + thunder` night — confirming clean underwater view and exact fog/sky restore on surfacing.
7. Run `restart(true)` check — confirming zero script errors or leaked weather nodes/fog.

- [ ] **Step 2: Inspect every screenshot with `read_file` and tune visual flaws**

Inspect every PNG directly and polish any issue spotted:
- Silhouette legibility at midday for all 8 fronts (distinct shapes, colors, zero overlap in 2-front pairings).
- Zero overlapping cloud face flashes or skyline clipping.
- *Wind Waker* wind ribbons look crisp, curved, and unmistakable.
- Rain/snow visually stop under overhangs while falling outside.
- `CelEffect` terrain bands stay crisp and readable under `Thunderstorm` overcast and `Heatwave` ochre flares.
- Check `godot.log` from the capture run: **0 `SCRIPT ERROR`, 0 `ERROR:`**, and healthy frame times under paired squalls.

- [ ] **Step 3: Clean up any temporary capture script and commit final visual tuning**

Remove any temporary script created for Step 1 (`git status` must show only intentional game/doc files). Commit any tuning adjustments:
```bash
git add game/look/
git commit -m "polish(weather): tune stylized cloud silhouettes, Wind Waker ribbons, and per-front cel lighting"
```
