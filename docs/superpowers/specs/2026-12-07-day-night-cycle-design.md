# Day–Night Cycle & Cel Lighting — Design (short)

Source: design conversation on 2026-12-07. **(user)** = decided by the creator; **(my call)** = filled in, open to correction.
Builds on [solo-loop](2026-12-01-solo-loop-design.md).

## Intent

Players currently have no sense of time passing during a run: `Sun` never moves, and `sky.gd` only tweens brightness on discrete phase transitions. The sun and moon should visibly arc across the sky in sync with `RunClock` (`DAY` → `DUSK` → `NIGHT` → `DAWN`) so players read remaining time naturally from the sky and shadows, with no HUD clock.

## Findings in `dk-voxel-engine`

- **Light direction is not baked.** `voxel_mesher.cpp` only bakes per-vertex AO (`COLOR.a`). Both terrain (`voxel_terrain_cel.gdshader`) and water (`voxel_water.gdshaderinc`) shade live from Godot's `DirectionalLight3D`s.
- **What broke dynamic lighting:**
  1. `game/look/cel/cel_outline.glsl` maps every opaque pixel's luminance through a single daytime `cel_ramp.tres` whose lowest stop is `sRGB(0.28, 0.30, 0.34)`, preventing darkness at night, forcing daytime tints, and crushing dim scenes into 1–2 bands.
  2. `voxel_water.gdshaderinc` holds static daytime `sky_color` / `sky_horizon_color` / `water_color` / `caustic_strength` uniforms that `sky.gd` never updates.
  3. `sky.gd` never rotates `city.sun`, never tints sun/ambient/fog colors, and has no moon light for night.
- Because no engine C++ changes are needed, **all edits stay in `flooded-city-tower`** (`dk-voxel-engine` untouched, matching `ENGINE_VERSIONS.md`) **(my call)**.

## Goals

- **Continuous sun & moon arc (user):** Sun moves visibly across the sky through `DAY` and sets during `DUSK`; a cool **moonlit night (user)** follows, with the Moon arcing across `NIGHT` until `DAWN`, keeping tower geometry and climbers readable with directional shadows while letting players judge how close dawn is.
- **Atmospheric, legible night:** Genuine night darkness (no grey `0.28` sRGB floor) with crisp cel banding, cool moonlight shadows, and vivid warm glow from the Tower Core, burning voxels, sparks, and climber eyes.
- **Coherent world look:** Sky, ground horizon, fog, ambient light, flood reflections, water color, caustics, and swell all move together continuously without popping or fighting `FloodUnderwater`.
- **Zero M1 frame-budget regression:** No extra compute passes; only one shadow-casting directional light active at a time.

## Non-goals / anti-goals

- No HUD clock or numeric timer (solo-loop design).
- No change to `RunClock` phase durations (`DAY` 5:00, `DUSK` 1:00, `NIGHT` 3:00), flood rise timing, or swarm schedule.
- No edits to `/Users/jeremyzhao/Development/godot/dk-voxel-engine` **(my call)**.
- Failure even if it "works": light shining upward from beneath the horizon; visible shadow pop at twilight; night washed out to mid-grey; water still reflecting noon blue at midnight; diving at dusk clobbering underwater fog or restoring stale daytime fog on surfacing.

## Approaches

1. **Exposure-normalized post-process cel pass with dynamic tint + HDR emissive pass-through — Picked (user).**
   Keep `CelEffect` banding the whole scene (voxels, Core, devices, climbers stay unified) with zero extra GPU passes. Push per-frame `lum_gain`, `output_scale`, `shadow_tint`, and `highlight_tint` to `cel_outline.glsl` via push constants so dusk/night use the full ramp without grey floors, while HDR emissives (`lum > 0.55..1.1`) pass through un-darkened.
2. **Multi-ramp 2D LUT (authored ramp per phase).** Direct inspector control per phase, but cross-fading hard-stepped (`CONSTANT`) ramps creates double-band ghosts during transitions and still requires separate HDR emissive handling.
3. **Move cel banding into `voxel_terrain_cel.gdshader`'s `light()` pass.** Cleanest separation of albedo and lights, but `StandardMaterial3D` props (Core, devices, crates, climbers) would lose cel shading unless converted to custom cel shaders.

## Design

- **Clock progress (`game/run/run_clock.gd`):**
  - Expose `phase_progress() -> float` (`0.0..1.0` elapsed fraction of the current phase; `1.0` at `DAWN`) and `set_phase_progress(phase: int, progress: float)` **(my call)** for deterministic testing and creative-mode scrubbing.
  - Existing `phase_changed` signal, `durations`, and flood rise stay unchanged; scaling `durations` in tests (`test_run.gd`, `test_balance.gd`) automatically scales the sky arc.
- **Sun & Moon rig (`game/world/city_world.tscn`, `game/world/city_world.gd`):**
  - Add a `Moon` `DirectionalLight3D` sibling to `Sun`, exposed as `@onready var moon: DirectionalLight3D = $Moon` (and `@onready var underwater: FloodUnderwater = $Underwater`).
  - `CelEffect.light()` disables `light_specular` on `Moon` as well as `Sun` so cel bands stay view-independent.
  - Both orbit on the same tilted plane (~27° off vertical, rising east `+X`, peaking ~63° high toward south, setting west `-X`) **(my call)** so midday shadows stay angled and never hit a zenith gimbal flip.
  - Phase mapping **(my call)**:
    - `DAY` (`0..1`): Sun elevation rises from ~15° east → ~63° midday → ~15° west.
    - `DUSK` (`0..1`): Sun drops from ~15° west to ~-8° below horizon; Moon rises opposite from ~-8° east to ~15° east.
    - `NIGHT` (`0..1`): Moon arcs from ~15° east → ~63° midnight → ~12° west.
    - `DAWN`: Sun sits cleanly above the eastern horizon (~15°) in warm dawn light; Moon below horizon.
  - **Pop-free shadow handoff:** Energy fades smoothly to `0.0` before a body crosses `0°` elevation (never lighting undersides from underground). Only the active above-horizon light has `shadow_enabled = true`, switching while both energies are `0.0` in mid-twilight so shadows never snap and M1 only ever renders one directional shadow map.
- **Exposure-normalized cel pass (`game/look/cel/cel_effect.gd`, `game/look/cel/cel_outline.glsl`):**
  - Add properties on `CelEffect` (defaults preserve today's exact daytime look):
    - `lum_gain := 1.0`, `output_scale := 1.0`
    - `shadow_tint := Color.WHITE`, `highlight_tint := Color.WHITE`
  - Append to `cel_outline.glsl` push constants (52 → 96 bytes, std430-aligned, under Vulkan's 128-byte minimum):
    - Compute `x = clamp(pow(lum * lum_gain, 1.0 / 2.2), 0.0, 1.0)`.
    - Sample `ramp`, convert to linear, multiply by `mix(shadow_tint.rgb, highlight_tint.rgb, x) * output_scale`.
    - Blend smoothly back to raw `col` via `smoothstep(0.55, 1.1, lum)` so glowing emissives (Core heart, mutant eyes, burning embers, sparks) pop cleanly and trigger bloom at night.
- **Continuous sky controller (`game/look/sky.gd`):**
  - Replace discrete 20 s tweens with continuous `_process()` sampling of a keyframed look curve across `DAY` → `DUSK` → `NIGHT` → `DAWN` (plus `apply_cycle(phase, progress)` so tests and initial frame start immediately in the right state).
  - Drives: `Sun` & `Moon` transforms, `light_color`, `light_energy`, `shadow_enabled`; `ProceduralSkyMaterial` (`sky_top_color`, `sky_horizon_color`, `ground_bottom_color`, `ground_horizon_color`); `Environment` (`ambient_light_color`, `ambient_light_energy`); `FloodUnderwater.set_air_fog_color()` (updates live fog when above water, or `_saved` fog color when submerged so diving/surfacing never desyncs); `flood.material` (`sky_color`, `sky_horizon_color`, `water_color`, `caustic_strength`, `wave_strength`); and `CelEffect` (`lum_gain`, `output_scale`, `shadow_tint`, `highlight_tint`).
- **Creative-mode time scrub (`game/debug/creative.gd`, `game/debug/creative_ui.gd`) (my call):**
  - While CreativeMode (`F1`) is on, `[` / `]` step the clock backward/forward so time-of-day visuals can be inspected live without waiting 9 minutes.

## Left to the builder

- Exact keyframe color/energy/gain values across Morning, Noon, Afternoon, Dusk, Twilight, Midnight, and Dawn — tuned by taking real-renderer screenshots in Godot at each phase and verifying readability and cel bands.
- Tuning `directional_shadow_max_distance` and shadow bias at low grazing sun/moon angles (~10–15° elevation) to avoid shadow acne or clipped tower shadows.
- Automated headless tests (`tests/test_sky.gd`) covering sun/moon arc monotonicity, zero energy below horizon, single active shadow caster, water/fog/cel-parameter sync, and underwater fog preservation, plus ensuring `tests/run.sh` stays green.
