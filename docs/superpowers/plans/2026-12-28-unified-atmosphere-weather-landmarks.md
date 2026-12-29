# Unified Atmosphere, Weather & Major POI Readability Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the broken `ddf70fa` weather/clouds (~5,300 lines) and `e92210b` sphere-stack landmark smoke with one unified BotW/PEAK-inspired `AtmosphereDirector` driving painterly sky-dome clouds, a post-cel 3-band + HDR-`YFog` + Mie `g=0.8` compositor pass, dynamic rain wetness, scrolling cloud shadows, all 8 reworked weather fronts, and natural atmospheric signatures for all 6 major POIs using authored textures from `All In 1 Vfx Toolkit v2.1.unitypackage`.

**Architecture:** One `AtmosphereDirector` computes a single per-frame `AtmosphereState` (day/night keyframes + blended `WeatherProfile`s + squall/shelter/wind) and pushes it to: (1) `sky_backdrop.gdshader` (2-layer painterly clouds + 2-slot upwind Midday forecasts, infinite distance), (2) `AtmosphereEffect` (`PRE_TRANSPARENT` GLSL compute right after `CelEffect` and before `VoxelSceneColorEffect`), (3) `[shader_globals]` consumed by `atmosphere_fog.gdshaderinc`, game-local `flood_water.gdshader`, `voxel_terrain_cel.gdshader` (wetness + hemisphere bounce), `LocalWeatherFx`, and batched `MultiMesh` `PoiAtmosphere`.

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, GLSL 450 compute shaders (`RenderingDevice` / `CompositorEffect`), Godot spatial/sky shaders, Python 3 + Pillow (one-time texture extraction from `.unitypackage`), `tools/play/play.sh` live visual verification.

**Spec:** [2026-12-28-unified-atmosphere-weather-landmarks-design.md](../specs/2026-12-28-unified-atmosphere-weather-landmarks-design.md)

## Global Constraints

- **No tests allowed (`AGENTS.md`):** Do not create, restore, or run automated tests, and do not add a `tests/` directory. Verify every task via Godot `--headless --quit` load/parse checks, shader compilation logs, and live visual screenshot checks via `tools/play/play.sh` (inspecting output PNGs directly).
- **No edits inside `addons/dk_voxel/`:** Ocean horizon fogging uses a game-local `game/look/atmosphere/flood_water.gdshader`; terrain wetness/hemisphere uses existing game-local `game/look/cel/voxel_terrain_cel.gdshader`.
- **Compositor order (`game/world/city_world.tscn`):** `[CelEffect (PRE_TRANSPARENT), AtmosphereEffect (PRE_TRANSPARENT), VoxelSceneColorEffect (PRE_TRANSPARENT), VoxelUnderwaterEffect (POST_TRANSPARENT)]`. `Environment.fog_enabled` stays `false` above water.
- **No procedural math slop:** Zero hard `step()` SDF snowflakes, macaroni wind ribbons, wobbly `sin()` steam circles, or stacked grey low-poly spheres. Use curated `All In 1 Vfx Toolkit` PNGs (`<= 512×512`) with soft noise alpha-erosion and depth soft-fade.
- **Preserved gameplay contracts:** Keep `Weather` (`tonight`, `heading`, `ramp()`, `squall()`, `visible()`, `active()`, `strike_warned`, `strike_resolved`, `clear()`, `Sight.reach`), `StormDebris` gameplay, `Landmarks` `40 m` spawning & `source_at()`, and `Creative` debug hooks intact.
- **M1 60+ fps budget:** Keep `AtmosphereEffect` single-dispatch (`8×8` workgroups, snapshot copy only when `heat_shimmer > 0.001`) and batch all 6-POI puffs into shared-material `MultiMeshInstance3D` pools.

## Review Focus

1. **Underwater ↔ Surface transition during active Fog/Heatwave/Storm:** Submerging must disable `AtmosphereEffect`, switch water to `voxel_water_under.gdshader`, and enable `VoxelUnderwaterEffect` + underwater depth fog; surfacing must restore `Environment.fog_enabled = false`, re-enable `AtmosphereEffect`, and restore `flood_water.gdshader` with no fog stuck on or off. *(Verified in Task 3 & Task 7)*
2. **Paired Nights (Nights 3–5) with 2 Simultaneous Fronts (e.g., `cold`+`thunder`, `wind`+`surge`, `debris`+`fog`):** Both upwind forecast slots must render cleanly side-by-side (`-22°` / `+22°`) from Midday, blended air/fog densities must stay bounded without HDR blowout or black crush, and both local FX layers must run concurrently. *(Verified in Task 2, Task 4 & Task 7)*
3. **Flood Submergence & Run Restart (`main.gd:restart()`):** Rising flood above a Freighter boiler, Seawall cryo, or Island embers core (`flood.level > core.y + Landmark.CORE`) must permanently extinguish that POI's signature; restarting a run must reset `PoiAtmosphere`, `LocalWeatherFx`, `sky_flash`, and `atmo_*` shader globals with zero stale plumes or leaked nodes. *(Verified in Task 6 & Task 7)*
4. **Headless & `flat_room = true` Mode:** Running `--headless` or with `CityWorld.flat_room = true` must emit zero `RenderingDevice`/compositor errors, keep air calm/clear, and spawn zero POI plumes. *(Verified in Task 3 & Task 7)*
5. **Shelter Suppression & Crisp Near Transparents (`WeatherShelter`):** Stepping under a roof during `rain`/`cold` suppresses rain streaks and snowflakes inside the shelter grid; stepping behind a leeward wall during `wind` calms wind motes; close `Flames`, `LightningBolt`, `Pickup` wisps, and `Label3D` remain un-erased even at peak `fog` (`Sight.reach = 25 m`) or `heat` shimmer. *(Verified in Task 5 & Task 7)*

---

### Task 1: Curate & Extract Authored VFX Textures from `All In 1 Vfx Toolkit`

**Files:**
- Create: `game/look/atmosphere/textures/cloud_noise_a.png`
- Create: `game/look/atmosphere/textures/cloud_noise_b.png`
- Create: `game/look/atmosphere/textures/mist_puff_a.png`
- Create: `game/look/atmosphere/textures/mist_puff_b.png`
- Create: `game/look/atmosphere/textures/smoke_puff_a.png`
- Create: `game/look/atmosphere/textures/smoke_puff_b.png`
- Create: `game/look/atmosphere/textures/rain_streak.png`
- Create: `game/look/atmosphere/textures/snow_soft.png`
- Create: `game/look/atmosphere/textures/wind_wisp.png`
- Create: `game/look/atmosphere/textures/dust_mote.png`
- Create: `game/look/atmosphere/textures/lightning_trail.png`
- Create: `game/look/atmosphere/textures/shadow_disc.png`
- Create: `game/look/atmosphere/textures/heat_distortion_normal.png`

**Interfaces:**
- Consumes: `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (read-only archive)
- Produces: The 13 normalized `<= 512×512` PNG assets under `res://game/look/atmosphere/textures/` referenced by `sky_backdrop.gdshader`, `atmosphere_effect.gd`, `soft_mist.gdshader`, `soft_streak.gdshader`, `lightning_bolt.gdshader`, and `debris_vfx.gd`.

- [ ] **Step 1: Generate contact sheets of candidate textures from the Unity package into scratch**

Write a short temporary script in `<scratch>/preview_vfx_pack.py` that reads `Noise/`, `Shapes/`, `Trails/`, and `Distortion Normal Maps/` from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` and builds small labeled grid contact sheets (PNGs) in `<scratch>/vfx_previews/`. Visually inspect the contact sheets with `read_file` to pick clean, soft, painterly (non-digital, non-hard-geometric) candidates for each of the 13 roles:
- `cloud_noise_a.png`, `cloud_noise_b.png`: seamless soft billowing cloud/FBM noise (512×512, grayscale/RGB).
- `mist_puff_a.png`, `mist_puff_b.png`: soft feathery cloud/mist puff shapes with gentle feathered edges (256×256).
- `smoke_puff_a.png`, `smoke_puff_b.png`: fuller painterly billowing smoke puffs for Freighter plumes & surge steam (256×256).
- `rain_streak.png`: ultra-thin soft vertical tapered streak (128×256).
- `snow_soft.png`, `dust_mote.png`: soft circular radial glow/mote dots (128×128).
- `wind_wisp.png`: delicate painterly wispy wind trail (256×128).
- `lightning_trail.png`: jagged organic lightning bolt trail (256×256).
- `shadow_disc.png`: soft feathered radial disc for Storm Debris ground telegraph (128×128).
- `heat_distortion_normal.png`: smooth tiling wave normal map from `Distortion Normal Maps/` (256×256).

- [ ] **Step 2: Extract, resize (`<= 512×512`), and save the 13 chosen PNGs into `game/look/atmosphere/textures/`**

Ensure tiling textures (`cloud_noise_a`, `cloud_noise_b`, `heat_distortion_normal`) preserve tileability on resize (`Image.LANCZOS`), and ensure `rain_streak` / `mist_puff` / `smoke_puff` / `snow_soft` / `dust_mote` / `wind_wisp` / `shadow_disc` have clean soft luminance or alpha falloff to zero at texture borders (no square box edges!).

- [ ] **Step 3: Verify Godot imports all 13 textures cleanly**

Run: `godot --headless --path . --import --quit` (using the repo's Godot binary from `tools/play/play.sh` / `PATH`).
Expected: Exit 0, zero import errors, `.import` files generated for all 13 textures in `game/look/atmosphere/textures/`.

- [ ] **Step 4: Commit**

```bash
git add game/look/atmosphere/textures/
git commit -m "assets(atmosphere): import curated painterly VFX textures for sky, weather, and POIs"
```

---

### Task 2: `AtmosphereState`, `WeatherProfile` (All 8 Fronts) & Shared `atmosphere_fog.gdshaderinc`

**Files:**
- Modify: `project.godot` (`[shader_globals]` section)
- Create: `game/look/atmosphere/atmosphere_state.gd`
- Create: `game/look/atmosphere/weather_profile.gd`
- Create: `game/look/atmosphere/atmosphere_fog.gdshaderinc`

**Interfaces:**
- Consumes: `Weather` (`FRONTS`), `WeatherShelter`
- Produces:
  - `project.godot` shader globals:
    - `atmo_fog_inner_color` (`color`), `atmo_fog_inner_params` (`vec4`: `start, end, max_alpha, 0`)
    - `atmo_fog_scatter_color` (`color`), `atmo_fog_scatter_params` (`vec4`: `start, end, max_alpha, 0`)
    - `atmo_fog_world_color` (`color`), `atmo_fog_world_params` (`vec4`: `start, end, max_alpha, density_override`)
    - `atmo_yfog_color` (`vec4`: linear HDR RGB + `max_alpha`), `atmo_yfog_params` (`vec4`: `flood_y, y_start, y_end, falloff`)
    - `atmo_sun_dir` (`vec3`), `atmo_sun_scatter_color` (`vec4`: linear HDR RGB + `mie_strength`), `atmo_mie_g` (`float`, default `0.8`)
    - `atmo_rain_wetness` (`float`), `atmo_hemi_sky` (`color`), `atmo_hemi_ground` (`color`)
    - `atmo_cloud_shadow_params` (`vec4`: `wind_x, wind_z, time, strength`)
  - `AtmosphereState` (`class_name AtmosphereState extends RefCounted`) with all typed fields for time-of-day, sun/moon, 3-band fog, HDR `YFog`, Mie, 4-stop clouds (`cloud0_*`, `cloud1_*`), 2 forecast slots (`slot0_kind`, `slot0_dir`, `slot0_weight`, `slot0_tint`, `slot1_*`), cel tints/gain, water tint/waves/caustics, `wind_dir`, `wind_speed`, `rain_wetness`, `cloud_shadow_strength`, `heat_shimmer`, `overcast`, `sky_flash`, `sky_flash_color`, `approach`, `ramp`, `squall_intensity`, `altitude_factor`, `flood_level`, `cam_pos`, `cam_forward`, `underwater`, `shelter`, and `layers: Dictionary` (`rain`, `snow`, `spindrift`, `wind_motes`, `fog_wisps`, `surge_steam`, `heat_dust`, `debris_ash`).
  - `WeatherProfile` (`class_name WeatherProfile extends RefCounted`):
    - `static func get_profile(front: StringName) -> Dictionary` for all 8 fronts (`&"rain"`, `&"thunder"`, `&"cold"`, `&"wind"`, `&"heat"`, `&"fog"`, `&"debris"`, `&"surge"`).
    - `static func blend_profiles(fronts: Array[StringName], approach: float, ramp: float, squall: float, altitude: float) -> Dictionary` — handles 0, 1, or 2 simultaneous fronts (Review Focus #2: bounded max-blend for densities/overcast, normalized weighted average for tints, union/max for `layers`, clamping HDR multipliers safely).
    - `static func forecast_code(front: StringName) -> int` — stable integer ID `0..8` (`0 = none`, `1..8` for the 8 fronts) consumed by `sky_backdrop.gdshader`.
  - `atmosphere_fog.gdshaderinc`:
    - `vec4 atmo_eval_fog(vec3 world_pos, vec3 cam_pos)` returning `vec4(fog_rgb, fog_alpha)` using the exact BotW 3-band (`fog_inner`, `fog_scatter`, `fog_world`) + HDR `YFog` + Mie `g = 0.8` forward sun-scattering math.
    - `vec3 atmo_apply_fog(vec3 color, vec3 world_pos, vec3 cam_pos)` convenience wrapper.

- [ ] **Step 1: Register all `atmo_*` shader globals in `project.godot`**

Add the 14 `atmo_*` entries under `[shader_globals]` in `project.godot` with clean calm daytime defaults (including `atmo_mie_g = 0.8`, `atmo_rain_wetness = 0.0`, `atmo_hemi_sky = Color(0.84, 0.84, 0.96, 1)`, `atmo_hemi_ground = Color(0.47, 0.35, 0.25, 1)` matching BotW `master_field.baglenv`).

- [ ] **Step 2: Create `game/look/atmosphere/atmosphere_state.gd`**

Define `class_name AtmosphereState extends RefCounted` with all typed fields and defaults listed in `Interfaces`. Include a `func push_shader_globals() -> void` helper using `RenderingServer.global_shader_parameter_set()` so `AtmosphereDirector` pushes all `atmo_*` globals in one place.

- [ ] **Step 3: Create `game/look/atmosphere/weather_profile.gd`**

Define declarative profiles for all 8 fronts calibrated to BotW `normal.bwinfo` (`WeatherInfluence_1`, `EP_24` cold, `EP_48` humid, `EP_96` heat, `EP_168` dense fog) and the spec §5.2 table:
- `&"rain"`: `overcast=0.78`, `dir_energy_scale=0.58`, `ambient_energy_scale=1.65`, `mie_mul=2.0`, `rain_wetness=0.95`, humid sage-slate scatter (`fog_scatter` alpha `0.34`), `layers.rain=1.0`.
- `&"thunder"`: `overcast=0.95`, `dir_energy_scale=0.35`, `ambient_energy_scale=1.55`, `mie_mul=2.2`, `rain_wetness=1.0`, brooding dark sage-indigo scatter (`0.42`), `layers.rain=0.85`.
- `&"cold"`: `overcast=0.65`, `dir_energy_scale=0.70`, `yfog_start=0.0`, crisp steel-blue/lavender air (`fog_scatter` alpha `0.38`, `YFog` icy pale blue), `layers.snow=1.0`, `layers.spindrift=1.0`.
- `&"wind"`: `overcast=0.45`, `cloud_shear=1.0`, `wind_speed=28.0`, dusty ochre-cream horizon tint, `layers.wind_motes=1.0`.
- `&"heat"`: `overcast=0.0`, `cloud_clear=0.82`, `dir_energy_scale=1.22`, `mie_mul=2.8`, `heat_shimmer=1.0`, warm amber-ochre air tint, `layers.heat_dust=1.0`.
- `&"fog"`: `overcast=0.72`, `fog_world_end=28.0` (matching `Weather.FOG_SIGHT = 25 m` at peak!), `fog_world_alpha=0.96`, `yfog_start=-10.0`, pearl-white mist tint, `layers.fog_wisps=1.0`.
- `&"debris"`: `overcast=0.82`, `dir_energy_scale=0.52`, heavy dark umber-slate air tint, `layers.debris_ash=1.0`, `layers.wind_motes=0.5`.
- `&"surge"`: `overcast=0.86`, `dir_energy_scale=0.48`, `rain_wetness=0.6`, `water_wave_mul=1.8`, deep toxic-teal low `YFog`, `layers.surge_steam=1.0`.
Implement `blend_profiles()` so paired fronts (Review Focus #2) combine cleanly with clamped densities (`<= 0.98`), clamped HDR scatter, and normalized tint averages.

- [ ] **Step 4: Create `game/look/atmosphere/atmosphere_fog.gdshaderinc`**

Implement `atmo_eval_fog(vec3 world_pos, vec3 cam_pos) -> vec4` and `atmo_apply_fog(vec3 color, vec3 world_pos, vec3 cam_pos) -> vec3`:
- Compute distance `d = length(world_pos - cam_pos)` and unit view ray `ray = (world_pos - cam_pos) / max(d, 1e-4)`.
- Band 1 (`fog_inner`): `smoothstep(start, end, d) * max_alpha`.
- Band 2 (`fog_scatter`): `smoothstep(start, end, d) * max_alpha` (starts at `-5 m` so near/mid objects sit inside scattering air).
- Band 3 (`fog_world`): smooth distance ramp `1.0 - exp(-max(d - start, 0.0) / max(end - start, 1.0))` clamped to `max_alpha` (tightens to `25 m` during `fog` night!).
- HDR `YFog`: height-integrated factor anchored to `flood_y`: average height density along the ray segment from `cam_pos.y` to `world_pos.y` using `exp(-max(y - (flood_y + y_start), 0.0) / max(falloff, 1.0))`, scaled by distance ramp and `yfog_color.a` with HDR RGB preserved for bloom.
- Mie forward scattering (`g = atmo_mie_g ≈ 0.8`): Henyey-Greenstein phase `((1 - g^2) / (4*PI * pow(1 + g^2 - 2*g*cos_t, 1.5)))`, normalized and added smoothly into the combined fog color proportional to `atmo_sun_scatter_color.a`.
- Compose all 4 layers smoothly (`1 - prod(1 - a_i)`), weighting RGB by each layer's contribution so close objects retain crisp local material colors while mid/far silhouettes layer cleanly.

- [ ] **Step 5: Verify clean Godot load and script parse**

Run: `godot --headless --path . --quit`
Expected: Exit 0, zero GDScript parse errors and zero `shader_globals` errors in console output.

- [ ] **Step 6: Commit**

```bash
git add project.godot game/look/atmosphere/atmosphere_state.gd game/look/atmosphere/weather_profile.gd game/look/atmosphere/atmosphere_fog.gdshaderinc
git commit -m "feat(atmosphere): add AtmosphereState, 8-front WeatherProfile, and shared BotW fog shader include"
```

---

### Task 3: Post-Cel `AtmosphereEffect` (`atmosphere.glsl`) + Terrain Wetness/Hemisphere + Ocean Horizon Shader

**Files:**
- Create: `game/look/atmosphere/atmosphere.glsl`
- Create: `game/look/atmosphere/atmosphere_effect.gd`
- Create: `game/look/atmosphere/flood_water.gdshader`
- Modify: `game/look/cel/voxel_terrain_cel.gdshader:90-112`
- Modify: `game/look/flood_material.tres:1-10`
- Modify: `game/look/underwater.gd:1-81`
- Modify: `game/world/city_world.tscn` (`[Environment]` + `[Compositor]`)
- Modify: `game/world/city_world.gd` (helper `find_atmosphere_effect()` + flat-room guard)

**Interfaces:**
- Consumes: `AtmosphereState`, `atmosphere_fog.gdshaderinc`, `addons/dk_voxel/water/scene_color.glsl`, `game/look/atmosphere/textures/heat_distortion_normal.png`, `game/look/atmosphere/textures/cloud_noise_a.png`
- Produces:
  - `AtmosphereEffect` (`class_name AtmosphereEffect extends CompositorEffect`, `PRE_TRANSPARENT`):
    - `func set_state(s: AtmosphereState) -> void` (atomically snapshots render-thread uniform buffer via `RenderingServer.call_on_render_thread`, matching `CelEffect.set_look()`).
  - `FloodUnderwater` (`game/look/underwater.gd`):
    - `@export var atmosphere_effect: AtmosphereEffect`
    - When `on == true` (submerged): disables `atmosphere_effect`, swaps `flood.material.shader` to `SHADER_UNDER`, enables `Environment.fog_enabled = true` + `VoxelUnderwaterEffect`.
    - When `on == false` (surfaced): restores `flood.material.shader` to `SHADER_SURFACE` (`res://game/look/atmosphere/flood_water.gdshader`), restores `Environment.fog_enabled = false`, re-enables `atmosphere_effect` (Review Focus #1).

- [ ] **Step 1: Create `game/look/atmosphere/atmosphere.glsl`**

Write the `#[compute] #version 450` shader (`local_size_x = 8, local_size_y = 8, local_size_z = 1`):
- Bindings: `src` (snapshot sampler when `heat_shimmer > 0.001`, else reads directly or copies), `dst` (`rgba16f` color image), `depth_buf` (reverse-Z depth), `distort_tex` (`heat_distortion_normal.png`), `cloud_shadow_tex` (`cloud_noise_a.png`), plus a UBO (`std140`) holding `inv_view_proj`, `cam_pos`, `size`, all 3 fog bands, HDR `YFog`, `sun_dir`, `sun_scatter_color`, `mie_g`, `cloud_shadow_params`, and `heat_shimmer_params`.
- For `depth == 0.0` (sky): skip distance/height fog (optionally apply subtle distance heat shimmer when `heat_shimmer > 0.001` near horizon `abs(ray.y) < 0.25`).
- For `depth > 0.0` (post-cel opaque terrain):
  - Reconstruct `world_pos` from `inv_view_proj` + `depth` (exact pattern from `addons/dk_voxel/water/underwater.glsl`).
  - Apply scrolling world-XZ **cloud shadow modulation** (`mix(1.0, 0.84, cloud_mask * cloud_shadow_strength * up_mask)`), reconstructing approximate surface `up_mask` from neighbor depth cross product (exact pattern from `underwater.glsl:72-76`).
  - If `heat_shimmer > 0.001`, sample scrolling `distort_tex` scaled by `heat_shimmer * smoothstep(10.0, 95.0, d) * exp(-max(world_pos.y - flood_y, 0.0) / 80.0)` and offset `src` UV by `<= 3 px` (clamping to non-foreground depth so close foreground edges never bleed).
  - Evaluate the exact same 3-band fog + HDR `YFog` + Mie `g = 0.8` scattering formula as `atmosphere_fog.gdshaderinc` and blend into `col.rgb`.
  - Write `imageStore(dst, p, col)`.

- [ ] **Step 2: Create `game/look/atmosphere/atmosphere_effect.gd`**

Model directly on `game/look/cel/cel_effect.gd` and `addons/dk_voxel/water/underwater_effect.gd`:
- `effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT`.
- Guard `RenderingServer.get_rendering_device() == null` and `DisplayServer.get_name() == "headless"` (Review Focus #4).
- Allocate snapshot copy texture `_copy` lazily **only** when `heat_shimmer > 0.001` (reusing `addons/dk_voxel/water/scene_color.glsl`), otherwise read/write `color_image` in-place via `imageLoad`/`imageStore` (zero extra copy cost in non-Heatwave frames!).
- Implement `func set_state(s: AtmosphereState) -> void` packing the uniform buffer data on the render thread cleanly.

- [ ] **Step 3: Create `game/look/atmosphere/flood_water.gdshader` and update `flood_material.tres` & `underwater.gd`**

- Copy `addons/dk_voxel/water/voxel_water.gdshaderinc`'s body into `game/look/atmosphere/flood_water.gdshader` (keeping `render_mode blend_mix, cull_disabled, depth_draw_opaque;` and `#include "res://addons/dk_voxel/water/water_waves.gdshaderinc"` so wave sync stays 100% identical to `addons/dk_voxel/`), and `#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"`.
- At the end of `fragment()` when `!below`:
  ```glsl
  vec4 afog = atmo_eval_fog(wpos, CAMERA_POSITION_WORLD);
  ALBEDO *= (1.0 - afog.a);
  EMISSION = EMISSION * (1.0 - afog.a) + afog.rgb * afog.a;
  hl_weight *= (1.0 - afog.a);
  ```
- Point `game/look/flood_material.tres` to `res://game/look/atmosphere/flood_water.gdshader`.
- Update `game/look/underwater.gd`: point `SHADER` to `res://game/look/atmosphere/flood_water.gdshader`, add `@export var atmosphere_effect: AtmosphereEffect`, toggle `atmosphere_effect.enabled = not on` in `_switch(on)`, and ensure surfacing always restores `environment.fog_enabled = false` (Review Focus #1).

- [ ] **Step 4: Add BotW rain wetness & hemisphere fill to `game/look/cel/voxel_terrain_cel.gdshader`**

In `game/look/cel/voxel_terrain_cel.gdshader`, declare:
```glsl
global uniform float atmo_rain_wetness;
global uniform vec4 atmo_hemi_sky : source_color;
global uniform vec4 atmo_hemi_ground : source_color;
```
Inside `VOXEL_FRAGMENT_HOOK` (right before the SSR roughness check):
- `vec3 wn = object_space ? normalize(mat3(MODEL_MATRIX) * n) : n;`
- Apply subtle hemisphere albedo tinting (`mix(atmo_hemi_ground.rgb, atmo_hemi_sky.rgb, wn.y * 0.5 + 0.5)` at gentle ~14% strength so sunlit/shaded faces gain warm-cool richness without breaking material color readability).
- Apply BotW rain wetness (`float wet = clamp(atmo_rain_wetness * smoothstep(0.25, 0.85, wn.y), 0.0, 1.0);` — darken `ALBEDO *= mix(1.0, 0.72, wet);` and lower non-leaf `ROUGHNESS = mix(ROUGHNESS, min(ROUGHNESS, 0.22), wet);` so existing SSR reflections automatically gleam on wet roofs/rocks!).

- [ ] **Step 5: Wire `AtmosphereEffect` into `game/world/city_world.tscn` & `game/world/city_world.gd`**

- In `city_world.tscn`: set `Environment.fog_enabled = false` (keep `glow_enabled = true` with warm BotW bloom), add `SubResource("atmo")` (`AtmosphereEffect`) to `Compositor.compositor_effects` in exact order `[cel, atmo, copy, under]`, and wire `Underwater.atmosphere_effect = SubResource("atmo")`.
- In `city_world.gd`: add `func find_atmosphere_effect() -> AtmosphereEffect` so `AtmosphereDirector` locates it cleanly; in `_ready_flat_room()`, keep `AtmosphereEffect` in calm clear state without crashing when compositor is absent (Review Focus #4).

- [ ] **Step 6: Verify clean shader & compute compile in Godot**

Run: `godot --headless --path . --quit` (and a brief non-headless launch or `tools/play/play.sh` check to verify `atmosphere.glsl` SPIR-V compilation + `flood_water.gdshader` + `voxel_terrain_cel.gdshader` compile with zero GLSL errors).
Expected: Zero shader/SPIR-V errors, exit 0.

- [ ] **Step 7: Commit**

```bash
git add game/look/atmosphere/atmosphere.glsl game/look/atmosphere/atmosphere_effect.gd game/look/atmosphere/flood_water.gdshader game/look/cel/voxel_terrain_cel.gdshader game/look/flood_material.tres game/look/underwater.gd game/world/city_world.tscn game/world/city_world.gd
git commit -m "feat(atmosphere): add post-cel AtmosphereEffect, terrain rain wetness, and fogged flood water"
```

---

### Task 4: Painterly Sky-Dome Clouds & 8-Front Midday Horizon Forecast (`sky_backdrop.gdshader`)

**Files:**
- Modify: `game/look/sky_backdrop.gdshader`

**Interfaces:**
- Consumes: `game/look/atmosphere/textures/cloud_noise_a.png`, `game/look/atmosphere/textures/cloud_noise_b.png`, parameters pushed by `AtmosphereDirector`
- Produces: Complete `shader_type sky` uniform surface:
  - Base sky/celestial: `sky_top_color`, `sky_horizon_color`, `ground_bottom_color`, `ground_horizon_color`, `sun_color`, `sun_energy`, `moon_color`, `moon_energy`, `star_visibility`, `sky_flash`, `sky_flash_color`, `overcast`, `mie_strength`, `mie_g`.
  - Cloud canopy: `cloud_noise_a`, `cloud_noise_b`, `cloud_cover`, `cloud_darkness`, `cloud_shear`, `wind_dir`, `cloud_time`, `cloud_base_color`, `cloud_hi_color`, `cloud_shadow_color`, `cloud_rim_color`, `horizon_fog_color`.
  - 2-slot Midday upwind forecast (Review Focus #2): `slot0_kind` (`int 0..8`), `slot0_dir` (`vec3`), `slot0_weight` (`float`), `slot0_tint` (`vec3`), `slot1_kind`, `slot1_dir`, `slot1_weight`, `slot1_tint`.

- [ ] **Step 1: Upgrade `game/look/sky_backdrop.gdshader` with Rayleigh/Mie sky + 2-layer painterly clouds**

- Keep smooth sky gradient + sun/moon discs + twinkling stars.
- Add Mie forward-scattering halo around `LIGHT0_DIRECTION` (`g = mie_g ≈ 0.8`, scaled by `mie_strength`) so the horizon near the sun glows warm gold at dawn/dusk (Ref 2) and luminous in humid weather (Ref 1).
- Project `EYEDIR` onto a gentle cloud dome (`vec2 cuv = dir.xz / (max(dir.y, 0.0) + 0.22);`) for two layers (`Cloud0` broad cumulus + `Cloud1` high wispy veil) sampling `cloud_noise_a` and `cloud_noise_b` advected by `wind_dir * cloud_time`, with directional shear stretched along `wind_dir` when `cloud_shear > 0.0`.
- Evaluate one offset density tap toward the active light (`LIGHT0_DIRECTION` / `LIGHT1_DIRECTION`) for BotW directional cloud shading blending `cloud_shadow_color` → `cloud_base_color` → `cloud_hi_color` + backlit `cloud_rim_color` near the sun.
- Dissolve cloud opacity smoothly into `horizon_fog_color` near `dir.y ∈ [0.0, 0.12]` so clouds never clip or pop at the horizon and always stay visible overhead (never clipped by `far = 3000`).

- [ ] **Step 2: Add the 2-slot 8-front Midday upwind forecast function in `sky_backdrop.gdshader`**

Implement `apply_forecast_slot(inout vec3 col, inout float extra_cloud, vec3 dir, int kind, vec3 slot_dir, float weight, vec3 tint)`:
- Azimuthal mask centered on `slot_dir` (`smoothstep(0.45, 0.96, dot(normalize(dir.xz), normalize(slot_dir.xz)))`) so 2 paired fronts at `±22°` sit cleanly side-by-side without muddy overlap (Review Focus #2).
- Distinct natural sky signature per `kind` (`1..8` matching `WeatherProfile.forecast_code()`):
  1. `rain`: flat low dark slate cloud deck + soft vertical rain-curtain darkening touching `dir.y = 0`.
  2. `thunder`: taller dark bruised anvil silhouette + periodic soft internal sheet-lightning glow pulses (`hash(floor(TIME * 0.45))`).
  3. `cold`: pale luminous glacial steel-blue cloud wall + bright crisp mist band hugging `dir.y ∈ [0.0, 0.10]`.
  4. `wind`: sheared diagonal wind-swept ochre-cream cloud streaks streaming across mid-sky.
  5. `heat`: wide blistering golden-amber haze dome thickening the upwind horizon while clearing overhead cloud density.
  6. `fog`: level pearl-grey/white opaque mist bank rising smoothly from the sea line (`dir.y ∈ [0.0, 0.18]`).
  7. `debris`: heavy dark umber-slate ash bank with faint dark slanted fall streaks underneath.
  8. `surge`: low churning deep toxic-teal vapor wall rolling along the sea horizon (`dir.y ∈ [0.0, 0.14]`).

- [ ] **Step 3: Verify `sky_backdrop.gdshader` compiles cleanly**

Run: `godot --headless --path . --quit`
Expected: Zero shader compilation errors.

- [ ] **Step 4: Commit**

```bash
git add game/look/sky_backdrop.gdshader
git commit -m "feat(atmosphere): add 2-layer painterly clouds and 8-front horizon forecasts to sky shader"
```

---

### Task 5: Shared Textured Weather FX Kit (`soft_mist`, `soft_streak`, `LocalWeatherFx`, `DebrisVfx`, Refined `LightningBolt`)

**Files:**
- Create: `game/look/atmosphere/shaders/soft_mist.gdshader`
- Create: `game/look/atmosphere/shaders/soft_streak.gdshader`
- Create: `game/look/atmosphere/shaders/lightning_bolt.gdshader`
- Create: `game/look/atmosphere/weather_shelter.gd` (moved/copied cleanly from `game/look/weather/weather_shelter.gd`)
- Create: `game/look/atmosphere/lightning_bolt.gd` (refined from `game/look/weather/lightning_bolt.gd`)
- Create: `game/look/atmosphere/debris_vfx.gd`
- Create: `game/look/atmosphere/local_weather_fx.gd`
- Modify: `game/run/storm_debris.gd:63,134,152,155,175` (switch `DebrisFront.*` calls to `DebrisVfx.*`)

**Interfaces:**
- Consumes: Task 1 curated textures, `AtmosphereState`, `atmosphere_fog.gdshaderinc`, `WeatherShelter`
- Produces:
  - `soft_mist.gdshader`: Shared alpha-eroded billboard shader supporting both `GPUParticles3D` and `MultiMeshInstance3D` (`INSTANCE_CUSTOM.x = phase`, `.y = erosion_progress`, `.z = tint_mix`, `.w = alpha_mul`), with `hint_depth_texture` soft-particle fade (`soft_fade_dist`), waterline clip (`flood_y`), optional `roof_height_tex` shelter clip, and `atmo_apply_fog()` at each puff's own 3D world position.
  - `soft_streak.gdshader`: Velocity-stretched soft billboard shader with `roof_height_tex` shelter clip (Review Focus #5), `flood_y` clip, near-camera fade, and `atmo_apply_fog()`.
  - `LocalWeatherFx` (`class_name LocalWeatherFx extends Node3D`):
    - `func update_state(s: AtmosphereState) -> void`
    - `func spawn_strike_telegraph(at: Vector3, duration: float, flood_y: float) -> void`
    - `func spawn_strike_bolt(at: Vector3, flood_y: float) -> void`
    - `func clear() -> void`
  - `DebrisVfx` (`class_name DebrisVfx extends RefCounted`):
    - `static func make_telegraph_ring(flood_y: float) -> MeshInstance3D`
    - `static func update_telegraph_ring(ring: MeshInstance3D, progress: float, flood_y: float) -> void`
    - `static func orient_to_normal(node: Node3D, normal: Vector3) -> void`
    - `static func make_debris_chunk(rng: RandomNumberGenerator) -> MeshInstance3D`
    - `static func spawn_impact_burst(parent: Node3D, at: Vector3, normal: Vector3) -> void`

- [ ] **Step 1: Create `soft_mist.gdshader` and `soft_streak.gdshader`**

- `soft_mist.gdshader`: `render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;`. Camera-facing billboard preserving instance scale; multiplies `puff_tex` by scrolling `noise_tex` using smooth alpha erosion (`smoothstep(erode, erode + softness, shape * noise)` — zero hard `step()`!), computes soft depth fade against `hint_depth_texture`, clips below `flood_y` and (when `use_shelter > 0.5`) below `roof_height_tex`, tints by `base_color`/`lit_color`/`rim_color`, and finishes with `atmo_apply_fog(col, world_pos, CAMERA_POSITION_WORLD)`.
- `soft_streak.gdshader`: `render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;`. Aligns quad axis along `fall_dir` facing camera, samples `streak_tex` (`rain_streak.png`, `snow_soft.png`, `wind_wisp.png`, or `dust_mote.png`), enforces `roof_height_tex` shelter cutoff (Review Focus #5) and `flood_y` clip, fades within `0.8..2.0 m` of camera, and applies `atmo_apply_fog()`.

- [ ] **Step 2: Move `weather_shelter.gd` and refine `lightning_bolt.gd` + `lightning_bolt.gdshader`**

- Move `WeatherShelter` cleanly to `game/look/atmosphere/weather_shelter.gd` (same class name and API).
- Refine `lightning_bolt.gd` + `shaders/lightning_bolt.gdshader` under `game/look/atmosphere/`: texture the bolt ribbon with `lightning_trail.png`, tune core to BotW pale-gold/white (`Color(1.0, 0.98, 0.84)` HDR `2.8` with soft violet-blue outer corona, Ref 1), add a brief soft illuminated ground mist puff (`mist_puff_a.png`) at the impact point, and apply `atmo_apply_fog()` so distant bolts melt realistically into storm air without horizon seams.

- [ ] **Step 3: Create `game/look/atmosphere/debris_vfx.gd` and update `game/run/storm_debris.gd`**

- Implement the 5 static helpers on `DebrisVfx` using `shadow_disc.png` (soft feathered dark expanding ground shadow—no hard neon rings!), a faceted dark rubble chunk mesh tinted to scene lighting, and a self-freeing soft `smoke_puff_a.png` + spark burst on impact.
- Update the 5 `DebrisFront.*` call sites in `game/run/storm_debris.gd` to `DebrisVfx.*`.

- [ ] **Step 4: Create `game/look/atmosphere/local_weather_fx.gd`**

Build one clean `LocalWeatherFx` node managing lightweight pooled `GPUParticles3D` / `MultiMeshInstance3D` emitters driven by `s.layers` (each emitter only `emitting = true` and `visible = true` when its layer weight `> 0.01`):
- **Rain (`layers.rain`):** Fine hair-thin translucent streaks (`rain_streak.png`, `~500` particles, `width = 0.022 m`, `length = 1.6 m`, slanted along `s.wind_dir`) + subtle expanding water/roof splash rings + soft low white ground/water mist puffs (`mist_puff_a.png`, Ref 1). Roof-sheltered via `s.shelter`.
- **Snow & Spindrift (`layers.snow`, `layers.spindrift`):** Small soft snow motes (`snow_soft.png`, `~360` particles) + fast low-altitude blowing spindrift mist (`mist_puff_b.png`, Ref 3) scaling sharply with `s.squall_intensity`. Roof/leeward-sheltered.
- **Wind Motes / Sea Spray (`layers.wind_motes` + gentle ambient breeze):** Subtle wispy translucent spray/dust streaks (`wind_wisp.png`, attenuated by `1.0 - s.shelter.wind_cover * 0.9` so leeward safe pockets stay visibly calm, Review Focus #5).
- **Fog Parallax (`layers.fog_wisps`):** Slow, large, ultra-soft mist puffs (`mist_puff_a.png`, low opacity `~0.18`) drifting past camera inside thick fog.
- **Surge Steam (`layers.surge_steam`):** Dense billowing dark charcoal-crimson steam puffs (`smoke_puff_b.png`) with subtle scalding orange rim rising from `s.flood_level` up to `Weather.SURGE_BAND = 12 m`.
- **Heat Dust (`layers.heat_dust`) & Debris Ash (`layers.debris_ash`):** Sparse warm rising golden motes / falling dark ash motes (`dust_mote.png`).
- `clear()` stops all emitters and frees any transient bolts/rings cleanly.

- [ ] **Step 5: Verify clean Godot load and parse**

Run: `godot --headless --path . --quit`
Expected: Exit 0, zero GDScript or shader parse errors.

- [ ] **Step 6: Commit**

```bash
git add game/look/atmosphere/shaders/ game/look/atmosphere/weather_shelter.gd game/look/atmosphere/lightning_bolt.gd game/look/atmosphere/debris_vfx.gd game/look/atmosphere/local_weather_fx.gd game/run/storm_debris.gd
git commit -m "feat(atmosphere): add shared textured LocalWeatherFx, DebrisVfx, and refined LightningBolt"
```

---

### Task 6: Natural Atmospheric Notation for All 6 Major POIs (`PoiAtmosphere`)

**Files:**
- Create: `game/look/atmosphere/poi_atmosphere.gd`
- Modify: `game/world/landmarks.gd` (remove legacy `_make_plume()` sphere-stack logic & emit `signal laid`)

**Interfaces:**
- Consumes: `CityWorld` (`city.generator.get_pois()`, `city.landmarks.plan`, `city.flood.level`), `AtmosphereState`, `soft_mist.gdshader`, `LightningBolt`, curated puff/noise textures
- Produces:
  - `PoiAtmosphere` (`class_name PoiAtmosphere extends Node3D`):
    - `func lay(city: CityWorld) -> void` — reads `city.generator.get_pois()` and `city.landmarks.plan` (independent of `40 m` chunk load) and populates 3 batched `MultiMeshInstance3D` pools + Beacon Spire periodic arc anchors. Skips everything cleanly when `city.flat_room` or headless (Review Focus #4).
    - `func update_state(s: AtmosphereState) -> void` — animates wind-bent rising/cascading/drifting puffs, pushes lighting tint from `s`, checks flood submergence on a `0.5 s` timer (permanently extinguishing flooded boiler/cryo/embers & fading drowned island/ruin mist, Review Focus #3), and fires subtle periodic branching static arcs inside the Beacon Spire's storm collar.
    - `func clear() -> void` — clears all pools and state cleanly on restart (Review Focus #3).

- [ ] **Step 1: Clean up `game/world/landmarks.gd`**

- Remove `SMOKE_RANGE`, `SMOKE_HEIGHT`, `PLUME_CHECK`, `SMOKE_COLOR`, `SMOKE_PUFFS`, `_plume_root`, `_plumes`, `_plume_clock`, `_smoke_time`, `_ensure_plume_root()`, `_clear_plumes()`, `_make_plume()`, `_animate_plumes()`, and the plume loop in `_process()` (keeping `super._process(dt)`).
- Add `signal laid` emitted at the end of `lay()` so `AtmosphereDirector` rebuilds `PoiAtmosphere` automatically whenever a city lays out its landmarks.
- Preserve `deal()`, `pick()`, `source_at()`, and `_spawn()` (`40 m` `Landmark` voxel core) untouched.

- [ ] **Step 2: Create `game/look/atmosphere/poi_atmosphere.gd`**

Implement 3 batched `MultiMeshInstance3D` pools (`soft_mist.gdshader`, `use_shelter = 0.0`, full `atmo_apply_fog()`):
1. **Soot Smoke Pool (`smoke_puff_a.png` + `cloud_noise_b.png`):**
   - **Smoldering Freighters (`ship` / `boiler`):** 14 rising billowing puffs per boiler rising `0 → 68 m` (`scale 3.5 → 16.5 m`), bending progressively downwind along `s.wind_dir` (Death Mountain style, dark charcoal body + soft sunlit rim + subtle warm furnace underglow on lowest 2 puffs, `visibility_range_end = 700 m`). Permanently extinguishes when `s.flood_level > core.y + Landmark.CORE`.
   - **Sunken Island Embers (`island` / `embers`):** 7 slender warm pale-grey puffs rising `0 → 28 m` (`scale 1.2 → 5.5 m`, BotW campfire wisp, `450 m` range). Permanently extinguishes when `s.flood_level > core.y + Landmark.CORE`.
2. **Pale Mist / Cloud Halo Pool (`mist_puff_a.png` + `cloud_noise_a.png`):**
   - **Fractured Seawalls (`wall` / `cryo`):** 12 cascading pale-glacial frost-vapor puffs tumbling downward from the cryo core to the waterline and spreading laterally (`scale 4.5 → 12 m`, `620 m` range). Permanently extinguishes when cryo core floods.
   - **Floating Islands (`floating_island`):** 10 wide sunlit cloud/mist puffs (`scale 10 → 22 m`) orbiting/cradling the underside collar (`aabb.position.y + 4 m`) with wispy downwind tails (`800 m` range).
   - **Sunken Islands (`island`):** 6 low coastal surf-mist puffs (`scale 4 → 8 m`) ringing the waterline (`y = max(flood_y, 1.0) + 1.5 m`), fading cleanly once `flood_level` submerges the island crest (`aabb.end.y - 2.0`).
   - **Skyline Ruin Clusters (`ruin_cluster`):** 8 slow-drifting urban canyon mist puffs (`scale 12 → 24 m`) nestled at mid-height (`0.35..0.60` of cluster height, `580 m` range), fading out as Day-3 flood submerges the cluster.
3. **Storm Collar Pool (`smoke_puff_b.png` + `cloud_noise_a.png`):**
   - **Beacon Spire (`spire` / `mast`):** 12 brooding dark-indigo storm-mist puffs (`scale 11 → 20 m`) slowly swirling around the upper crown (`mast.y - 12 m .. mast.y + 18 m`, `900 m` range), plus a lightweight `2.5–5.0 s` timer spawning brief localized branching static arcs (`LightningBolt` crown mode, `14–22 m` radius around mast, no sky flash) while the mast is above flood level.

- [ ] **Step 3: Verify clean Godot load and parse**

Run: `godot --headless --path . --quit`
Expected: Exit 0, zero GDScript errors.

- [ ] **Step 4: Commit**

```bash
git add game/look/atmosphere/poi_atmosphere.gd game/world/landmarks.gd
git commit -m "feat(atmosphere): add batched natural atmospheric notation for all 6 major POIs"
```

---

### Task 7: `AtmosphereDirector` Wiring, Legacy `ddf70fa` Cleanup, Docs Sync & Live Visual Verification

**Files:**
- Create: `game/look/atmosphere/atmosphere_director.gd`
- Modify: `game/main.tscn` (replace `$Sky` with `$Atmosphere` running `atmosphere_director.gd`)
- Modify: `game/main.gd` (wire `atmosphere.weather = weather`, clear `atmosphere` on `_reset_run()`)
- Modify: `game/run/weather.gd` (remove `WeatherRig` instantiation & old `set_air_fog_density` calls—let `AtmosphereDirector` own all visual atmosphere/fog while `Weather` keeps gameplay `Sight.reach`, `strike_warned`, `strike_resolved`, `tonight`, `heading`, `ramp()`, `squall()`)
- Modify: `docs/design-docs/world-readability.md` (§3, §4, §5.3 synced to shipped system)
- Delete: `game/look/sky.gd` (+ `.uid`)
- Delete: `game/look/weather/` (all obsolete `ddf70fa` scripts, fronts, and procedural shaders + `.uid`s)

**Interfaces:**
- Consumes: `CityWorld`, `RunClock`, `Weather`, `AtmosphereState`, `WeatherProfile`, `AtmosphereEffect`, `WeatherShelter`, `LocalWeatherFx`, `PoiAtmosphere`, `CelEffect`, `Flood`
- Produces:
  - `AtmosphereDirector` (`class_name AtmosphereDirector extends Node3D`):
    - `@export var city: CityWorld`
    - `@export var clock: RunClock`
    - `var weather: Weather` (connects `strike_warned` & `strike_resolved` on set)
    - `func apply_cycle(phase: int, progress: float) -> void` (for deterministic inspection/debugging)
    - `func pulse_flash(strength: float, color := Color(0.86, 0.92, 1.0)) -> void`
    - `func clear() -> void`

- [ ] **Step 1: Implement `game/look/atmosphere/atmosphere_director.gd`**

- Author the 9 Day/Night base keyframes calibrated from BotW `normal.bwinfo` (`EP_0..7`) + `master_field.baglenv`:
  - Preserves existing `ORBIT_TILT = 27°`, sun/moon shadow handoff, and base water colors/waves/caustics.
  - Adds per-keyframe BotW `fog_inner`, `fog_scatter`, `fog_world`, **HDR `YFog` color (`> 1.0` in Morning/Dawn/Afternoon!)**, dynamic **Mie multiplier** (`0.15` night → `1.0` noon → `6.5` dawn/dusk with `g = 0.8`), 4-stop cloud palette (`Base`, `Highlight`, `Shadow`, `Rim`), and hemisphere sky/ground colors.
- In `_ready()`: guard headless & `city.flat_room` (Review Focus #4); instantiate `WeatherShelter`, `LocalWeatherFx`, and `PoiAtmosphere`; connect `city.landmarks.laid` and call `poi_atmosphere.lay(city)` if `landmarks.plan` is already populated.
- In `_process(dt)`:
  1. Compute `approach`, `ramp`, `squall_intensity`, `altitude_factor`, `sky_flash` decay, and `shelter.update()`.
  2. Blend base keyframe + `WeatherProfile.blend_profiles(weather.tonight, ...)` into one `AtmosphereState`.
  3. Push `state.push_shader_globals()` (`atmo_*`).
  4. Push `Sun`/`Moon`/`WorldEnvironment` ambient, `CelEffect.set_look()`, `Flood` water colors/waves/caustics, `sky_backdrop.gdshader` uniforms (including 2-slot forecast when `weather.visible()`), `AtmosphereEffect.set_state(state)`, `LocalWeatherFx.update_state(state)`, and `PoiAtmosphere.update_state(state)`.
- Connect `weather.strike_warned` → `local_fx.spawn_strike_telegraph()` and `weather.strike_resolved` → `local_fx.spawn_strike_bolt()` + `pulse_flash(1.2)`.

- [ ] **Step 2: Wire `main.tscn`, `main.gd`, and `weather.gd`, and delete obsolete `ddf70fa` files**

- Update `main.tscn`: replace `$Sky` (`sky.gd`) with `$Atmosphere` (`atmosphere_director.gd`, exporting `city = ../City`, `clock = ../RunClock`).
- Update `main.gd`: wire `$Atmosphere.weather = weather` and call `$Atmosphere.clear()` inside `_reset_run()` (Review Focus #3).
- Update `game/run/weather.gd`: remove `var rig: WeatherRig`, `WeatherRig.new()`, and direct `set_air_fog_density`/`set_air_fog_sky_affect` calls (visual fog is owned exclusively by `AtmosphereDirector`; keep `Sight.reach` gameplay visibility reduction intact!).
- Delete `game/look/sky.gd` (+ `.uid`) and the obsolete `game/look/weather/` directory (`git rm -r game/look/weather/` + `git rm game/look/sky.gd*`). Verify via `grep` that zero dangling references to `WeatherRig`, `AmbientClouds`, `WindRibbons`, `DebrisFront`, `CloudMeshes`, or `sky.gd` remain anywhere in `game/`.

- [ ] **Step 3: Sync `docs/design-docs/world-readability.md`**

Update §3, §4, §5.3, and §7 in `docs/design-docs/world-readability.md` to reflect `AtmosphereDirector`, sky-dome clouds & forecasts, post-cel `AtmosphereEffect`, global rain wetness, and natural atmospheric cues for all 6 major POIs.

- [ ] **Step 4: Run headless check + live visual verification via `tools/play/play.sh`**

1. Run `godot --headless --path . --quit` — verify exit 0, zero script/shader/missing-resource errors (Review Focus #4).
2. Run a temporary visual capture script in `<scratch>/verify_atmosphere.gd` via `tools/play/play.sh` (do NOT commit any test script into the repo!) that captures screenshots across:
   - Dawn & Noon panoramic vista showing painterly overhead clouds, BotW 3-band + HDR `YFog` air, Mie sun glow, and distant POI signatures (Freighter smoke, Seawall frost, Spire crown, Floating Island halo, Island surf/embers, Ruin canyon mist).
   - Midday upwind forecast & active Night for key fronts (`rain`+wet gleam, `thunder`+bolt, `cold`+spindrift, `wind`, `heat`+shimmer, `fog`+near crispness, `surge`, `debris`), plus a **paired front** night (`cold` + `thunder`, Review Focus #2).
   - **Underwater → Surface** cycle during active `fog`/`heat` verifying clean fog handoff (Review Focus #1).
   - **Under-roof shelter** during `rain`/`cold` verifying dry interior & crisp near pickups/flames (Review Focus #5).
   - **Flood rise** over a Freighter boiler + **`restart(true)`** verifying plume extinguishes and resets cleanly (Review Focus #3).
3. Inspect the captured PNGs directly with `read_file` and tune shader/profile constants (cloud contrast, fog distances, HDR `YFog` luminance, Mie intensity, POI plume scale/opacity) until every shot reads unmistakably like BotW's "feel of air" + PEAK's readability with zero artifacts.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(atmosphere): unify sky, post-cel BotW air, 8 weather fronts, and 6-POI atmosphere under AtmosphereDirector"
```
