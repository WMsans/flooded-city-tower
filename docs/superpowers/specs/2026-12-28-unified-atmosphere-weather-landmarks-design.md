# Unified Atmosphere, Weather & Major POI Readability Design

**Date:** 2026-12-28
**Status:** Approved
**Parent GDD:** [flooded_city_tower_gdd.md](../../design-docs/flooded_city_tower_gdd.md)
**Related Docs:** [world-readability.md](../../design-docs/world-readability.md), [weather-and-nights.md](../../design-docs/weather-and-nights.md), [archipelago-and-pois.md](../../design-docs/archipelago-and-pois.md)

---

## 1. Intent & The Why

Two separate visual systems in the current build both fail readability and aesthetic cohesion:

1. **Landmark notation (`e92210b447fd`, [landmarks.gd](../../../game/world/landmarks.gd)):** Only Freighter boilers get any distant cue, rendered as 9 stacked unshaded low-poly (`6×4`) translucent grey spheres (`0.7–3.6 m` wide, alpha `0.55 → 0.04`) wobbling in place. Beyond ~150 m they dissolve into faint floating beads, while the other five major POI archetypes have zero dedicated atmospheric presence.
2. **Weather & clouds (`ddf70fa9ebf4`, ~5,300 lines across 76 files):**
   - **Clouds are clipped / invisible:** [player.tscn](../../../game/player/player.tscn) sets `Camera3D.far = 3000.0`, while `AmbientClouds` places clusters at `radius = 2650–2850 m` and `height = 480–860 m` (`~2980 m` diagonal + `145 m` mesh half-width), clipping them at the far plane and tucking survivors at `10°–17°` elevation behind skyline ridges. Meanwhile [sky_backdrop.gdshader](../../../game/look/sky_backdrop.gdshader) draws no clouds at all.
   - **Particles & fronts feel awkward / procedural-slopped:** Wind ribbons use hard `step()` macaroni loop cutouts, snow uses SDF hexagons and striped rectangles, rain uses flat hard-cutout sticks, and surge steam uses `sin(ang*3)` wobbly circles—with zero artist-authored textures.
   - **Fog is cel-banded:** [cel_effect.gd](../../../game/look/cel/cel_effect.gd) runs at `PRE_TRANSPARENT` *after* Godot's opaque-pass fog, hard-banding atmospheric distance haze into stair-steps instead of smooth air.
   - **Split control:** `sky.gd`, `WeatherRig` (+ 8 isolated `fronts/*.gd`), `Landmarks`, and `CelEffect` fight over lighting, fog, wind, and visibility independently.

### Visual North Star
Unify **Sky/Clouds, Air/Fog, all 8 Weather Fronts, and all 6 Major POI atmospheric cues** under one **Atmosphere Director**, guided by:
- **Breath of the Wild / Tears of the Kingdom's "Feel of Air" (verified directly against the user's BotW Wii U install: `TitleBG.pack/WorldMgr/normal.bwinfo`, `Bootup.pack/Env/env.sgenvb`, and `Bootup_Graphics.pack/Shader/uking_terrain.product.sbfsha`):**
  - **3-band layered fog + HDR `YFog`:** `master_field.baglenv` stacks three fog bands (`fog_inner` `5–15 m` subtle veil, `fog_scatter` `-5–300 m` cool luminous scatter mist starting right at the camera, `fog_world` `20–300 m` warm aerial perspective) plus `normal.bwinfo`'s vertical `YFog` (`YFogStart = 20 m → YFogEnd = 160 m`) with **HDR linear colors (`> 1.0`)** so morning/humid mist glows softly into bloom instead of turning muddy grey.
  - **Dynamic Mie scattering (`g = 0.8`) + storm lighting shift:** `master_field.bksky` uses tight forward anisotropy (`g = 0.8`), while `normal.bwinfo` ramps `SkyRParam_mie_amplifier` **10× higher at dawn/dusk (`128` vs. noon `12`)** and `WeatherInfluence_1` doubles haze while dimming direct sun (`0.6×`), boosting ambient (`1.75×`), and softening shadows.
  - **2-layer art-directed clouds + projected cloud shadows:** `master_field.baglclwd` / `EnvPalette` uses two drifting cloud layers with explicit 4-stop color palettes (`Base`, `Highlight`, `Shadow`, `Rim`) dissolving into the same horizon fog, paired with `shadowTex_Projector` scrolling cloud shadows across terrain.
  - **Global dynamic rain wetness (`uking_deferred_direct_rain_calc` / `uking_dynamic_rain_ratio`):** Terrain surfaces darken and drop roughness during rain/storms so rocks and roofs gleam with cool sky reflections (Ref 1)—literally letting you *see* moisture on surfaces, not just particles in the air.
  - **Hemisphere bounce & warm bloom (`HemisphereLight` + `master_field.baglblm`):** Cool sky top fill + warm ground/sea bounce + warm bloom catching HDR `YFog`, Mie glow, and lightning.
  - **Death-Mountain-style natural POI atmosphere:** Unmistakable smoke caps, mist collars, and vapor cascades wrapping distant landmarks.
- **PEAK's Atmospheric Pressure & Readability:** Bold color-graded weather moods (blizzard whiteout, thick fog, storm gloom) where shelter vs. exposure feels immediate and high-contrast silhouettes remain legible.
- **Real Artist-Authored VFX Textures:** Replace procedural math cutouts with curated shape, noise, trail, and distortion-normal textures extracted from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (license verified Godot-compatible by the user).

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **One Unified Controller (`AtmosphereDirector`):** Single source of truth for day/night progression, sun/moon lighting, sky-dome clouds, post-cel air/fog/scattering/heat-shimmer, `CelEffect` lighting calibration, flood water reflections/color/waves, global wind vector, all 8 weather fronts, and all 6 major POI cues.
- **Always-Visible Painterly Sky Clouds:** Multi-layer noise-textured clouds rendered directly in the sky shader (infinite distance—never far-plane clipped), spanning overhead and the horizon, backlit by the sun/moon, and morphing organically with overcast and upwind incoming fronts.
- **Smooth Post-Cel "Feel of Air":** A lightweight `AtmosphereEffect` (`CompositorEffect` at `PRE_TRANSPARENT`, immediately after `CelEffect`) paired with a shared `atmosphere_fog.gdshaderinc` for transparents/ocean—delivering smooth distance aerial perspective, flood-anchored height fog, Mie forward sun-scattering, moisture/cold color atmospheres, and normal-map heat shimmer, never cel-banded and never erasing close VFX.
- **Complete Rework of All 8 Weather Fronts:** Rebuild `rain`, `wind` (Cyclone), `thunder`, `cold`, `heat`, `debris`, `surge`, and `fog`—both their **Midday upwind horizon forecasts** (supporting 2 paired fronts on Nights 3–5) and their **Dusk/Night local FX**—using authored textures and shared shaders, deleting the ~5,300 lines of `ddf70fa` front meshes/shaders.
- **Natural Atmospheric Notation for All 6 Major POIs:** Distinct, readable, wind-and-lighting-synced atmospheric signatures for Smoldering Freighters, Fractured Seawalls, Beacon Spire, Floating Islands, Sunken Islands, and Skyline Ruin Clusters, spawned decoupled from the `40 m` chunk load radius and respecting flood submergence.

### Non-Goals
- No HUD weather icons, compass bars, minimaps, or artificial neon/glowing POI beacons (all cues stay strictly diegetic and natural/atmospheric).
- No gameplay changes to [weather.gd](../../../game/run/weather.gd) or [storm_debris.gd](../../../game/run/storm_debris.gd) mechanics (damage, schedules, clash rules, squall timings, flood heights, shelter physics, or `Loot.NEAR = 40 m` streaming distance).
- No C++ or shader edits inside `addons/dk_voxel/` (ocean horizon fogging uses a game-local surface water shader under `game/look/atmosphere/`, leaving `addons/dk_voxel/` untouched).
- No automated tests (per `AGENTS.md`: **no tests are allowed in this repository**).

### Anti-Goals
- **No procedural math slop:** Zero hard `step()` SDF snowflakes, macaroni wind ribbons, wobbly `sin()` steam circles, or stacked grey sphere beads.
- **No cel-banded fog or horizon seam:** Distant islands, ocean surface, and sky must melt smoothly into each other.
- **No far-plane cloud clipping:** Clouds and horizon weather forecasts must never clip against `Camera3D.far = 3000 m`.
- **No M1 performance regression:** Keep `AtmosphereEffect` + sky shader + batched VFX well within the `64 fps` `DynamicResolution` budget (target `< 1.0 ms` total GPU overhead).

---

## 3. Constraints

- **Compositor Order ([city_world.tscn](../../../game/world/city_world.tscn)) *(my call—prevents transparent FX from being erased or split along the horizon)*:**
  1. `CelEffect` (`PRE_TRANSPARENT`) — cel-bands lit opaque terrain.
  2. **`AtmosphereEffect` (`PRE_TRANSPARENT`)** — applies smooth height fog, aerial perspective, Mie scattering, and optional heat-shimmer distortion to all opaque terrain *after* cel-banding and *before* water reflections/transparents; automatically disabled while `FloodUnderwater.is_underwater()` is true.
  3. `VoxelSceneColorEffect` (`PRE_TRANSPARENT`) — copies the cel-shaded + atmospherically fogged terrain so water reflections match the foggy skyline.
  4. Transparent pass — renders `Flood` ocean surface, `PoiAtmosphere`, `LocalWeatherFx`, `LightningBolt`, `Flames`, `Pickup` wisps/labels, each evaluating the exact same compact analytical fog helper (`atmosphere_fog.gdshaderinc`) at its own true 3D depth (or opting out for close UI labels/emissives).
  5. `VoxelUnderwaterEffect` (`POST_TRANSPARENT`) — enabled only when submerged.
- **Disabling Opaque Air Fog:** Above water, `Environment.fog_enabled` must stay `false` so Godot's opaque pass does not bake fog into pixels before `CelEffect`. When submerged, [underwater.gd](../../../game/look/underwater.gd) continues to turn on underwater depth fog and `VoxelUnderwaterEffect`, and restores `fog_enabled = false` on surfacing.
- **Ocean Horizon Fogging Without Editing `addons/dk_voxel/` *(my call)*:** Because [voxel_water.gdshader](../../../addons/dk_voxel/water/voxel_water.gdshader) renders in the transparent pass without writing depth and `#include`s `voxel_water.gdshaderinc` (which defines `fragment()` directly), create a game-local surface water shader (`game/look/atmosphere/flood_water.gdshader`) that mirrors `voxel_water.gdshaderinc` plus `atmosphere_fog.gdshaderinc` at the water surface's own world position. Point [flood_material.tres](../../../game/look/flood_material.tres) and [underwater.gd](../../../game/look/underwater.gd)'s above-water restore shader to it. This keeps `addons/dk_voxel/` untouched while letting the ocean melt seamlessly into the sky horizon and keeping near transparents (`Flames`, `LightningBolt`, `LocalWeatherFx`, `Pickup` labels) completely free of background-depth fog artifacts.
- **Headless & Flat-Room Compatibility:** Guard `DisplayServer.get_name() == "headless"` and `RenderingServer.get_rendering_device() == null` in both `AtmosphereEffect` and `AtmosphereDirector`. When `city.flat_room == true`, `AtmosphereDirector` stays calm/clear and spawns no POI signatures.
- **Preserved Runtime Contracts:**
  - `Weather` keeps `tonight`, `heading`, `ramp()`, `squall()`, `visible()`, `active()`, `strike_warned`, `strike_resolved`, `clear()`, and `Sight.reach`.
  - `Creative` (`game/debug/creative.gd`) continues to drive weather previews solely via `weather.tonight` and `clock.step_time()`.
  - `StormDebris` retains its exact gameplay logic, switching its 4 static visual calls from deleted `DebrisFront` to a lightweight `DebrisVfx` helper.
  - `Landmarks` retains `plan`, `deal()`, `pick()`, `source_at()`, and `40 m` `Landmark` voxel core spawning, removing its old `_make_plume()` sphere-stack logic in favor of `PoiAtmosphere`.
- **Lean Texture Footprint:** Extract only a curated subset (~15–22 textures, max `512×512`) from `All In 1 Vfx Toolkit v2.1.unitypackage` into `game/look/atmosphere/textures/`.

---

## 4. Approaches Considered

### Approach 1: Unified `AtmosphereDirector` + Sky-Dome Cloud Shader + Post-Cel `AtmosphereEffect` Compositor + Shared Textured VFX Kit *(Selected)*
Replace `sky.gd` and `WeatherRig` (+ all 8 `fronts/*.gd`) with one data-driven `AtmosphereDirector`. Render painterly clouds and upwind forecasts directly in `sky_backdrop.gdshader` (zero clipping), compute smooth BotW height/aerial/Mie fog and heat shimmer in a post-cel `AtmosphereEffect` compute pass, and power all local weather FX and all 6 POI signatures from shared alpha-eroded textured shaders using `All In 1 Vfx Toolkit`.
- *Trade-off:* Adds one GLSL compute compositor effect (~120–160 lines) and a game-local surface water shader (`flood_water.gdshader`) sharing `atmosphere_fog.gdshaderinc`, in exchange for authentic BotW "feel of air", zero fog cel-banding, zero horizon-split transparent FX, zero cloud clipping, M1-friendly cost, and removing ~5,300 lines of isolated per-front code.

### Approach 2: Unified `AtmosphereDirector` + Godot Native `VolumetricFog` + Textured VFX Kit
Same unified controller, sky-dome clouds, and textured VFX, but rely on Godot's built-in `VolumetricFog` / `FogVolume` and patch `cel_outline.glsl` to fade cel-banding over distance.
- *Trade-off:* Less custom GLSL and native 3D light shafts, but froxel volumetric fog is heavy on M1 GPUs, lacks custom heat-shimmer distortion and artistic Mie/height-fog control, and `FogVolume` range (~64–128 m) cannot cover 400–850 m POI signatures.

### Approach 3: In-Place Overhaul of `WeatherRig` & `Landmarks` with Authored Textures
Keep `sky.gd`, `CelEffect`, and Godot's standard exponential fog; pull clouds inside `far = 3000` with sprites, swap `fronts/*.gd` shaders to authored textures, and expand `landmarks.gd` to 6 POIs.
- *Trade-off:* Lowest structural change, but fails the core "feel of air" goal: flat opaque fog stays cel-banded, there is no height fog/sun-scattering/heat shimmer, and sky/weather/landmarks remain split across separate controllers.

**Why Approach 1:** It directly resolves every technical root cause (far-plane clipping, cel-banded fog, disconnected controllers, procedural shader slop) while fitting cleanly into the project's existing `RenderingDevice` Compositor architecture.

---

## 5. Detailed Design

### 5.1 Unified Controller (`AtmosphereDirector`, `AtmosphereState`, `WeatherProfile`)

**Location:** `game/look/atmosphere/` (replaces `game/look/sky.gd` and all of `game/look/weather/` except reusable `weather_shelter.gd` and refined `lightning_bolt.gd`).

- **Wiring ([main.tscn](../../../game/main.tscn), [main.gd](../../../game/main.gd), [weather.gd](../../../game/run/weather.gd)):**
  - Replace the `$Sky` node in `main.tscn` with `$Atmosphere` running `AtmosphereDirector` (`@export var city: CityWorld`, `@export var clock: RunClock`).
  - In `main.gd`, wire `atmosphere.weather = weather` (and `weather.atmosphere = atmosphere`, replacing `weather.rig = WeatherRig.new()`).
  - `AtmosphereDirector` owns and updates `WeatherShelter`, `LocalWeatherFx`, `PoiAtmosphere`, and pushes state to `sky_backdrop.gdshader`, `AtmosphereEffect`, `Sun`/`Moon`/`WorldEnvironment`, `CelEffect`, and `Flood`.
- **Single Per-Frame `AtmosphereState`:**
  Computed once per frame in `AtmosphereDirector._process(dt)` by combining:
  1. **Day-Night Base Palette** (preserving the 9 existing cycle keyframes across Day/Dusk/Night/Dawn, tilted `27°` sun/moon orbit, shadow handoff, and base water caustics/waves).
  2. **Declarative `WeatherProfile` Table (all 8 fronts):** Each front is a compact data definition (no 300-line per-front script!), specifying:
     - *Sky & Clouds:* `cloud_cover`, `cloud_thickness`, `cloud_darkness`, `cloud_shear`, `cloud_tint`, `forecast_kind`, `forecast_tint`.
     - *Air & Fog (`AtmosphereEffect`):* `dist_fog_density`, `height_fog_density`, `height_fog_falloff`, `air_tint`, `air_tint_weight`, `mie_strength`, `heat_shimmer`, `moisture_sheen`.
     - *Lighting & Cel:* `overcast`, `dir_energy_scale` (e.g. `~0.6` in rain/storm matching BotW `WeatherInfluence_1`), `ambient_tint`, `ambient_energy_scale` (e.g. `~1.75` boost under overcast), `hemi_sky_color`, `hemi_ground_color`, `cel_shadow_tint`, `cel_highlight_tint`, `cel_lum_gain_mul`, `cel_output_scale_mul`, `water_wave_mul`, `rain_wetness` (drives global sky-facing terrain darkening & low-roughness SSR gleam in [voxel_terrain_cel.gdshader](../../../game/look/cel/voxel_terrain_cel.gdshader)), `cloud_shadow_strength`.
     - *Wind & Local FX:* `wind_speed`, `local_layers` (bitmask/dictionary enabling rain, snow/spindrift, wind motes/spray, fog wisps, surge steam, heat dust, debris ash).
  3. **Envelope Modulators:**
     - `approach` (`0.0` Day morning → `0.15..0.55` Midday-to-Dusk forecast → `1.0` Dusk/Night active, smooth `3.0 s` Dawn clear).
     - `ramp` (`weather.ramp()` for active Dusk/Night intensity).
     - `squall_intensity` (smooth envelope tracking `lull` `0.35` → `telegraph` `0.70` → `squall` `1.0`).
     - `altitude_factor` (scales weather intensity smoothly with camera height above `flood_level`, matching `Weather.ALTITUDE_FULL = 80.0 m`).
     - `shelter` (`WeatherShelter`: `roof_cover`, `wind_cover`, `roof_height_tex`, `grid_origin_xz`, `grid_span`).
     - `sky_flash` (decaying flash triggered by `weather.strike_resolved` or distant thunder bank flashes).
  4. **Paired-Front Blending (Nights 3–5):** When `weather.tonight` has 2 fronts, blend air/lighting profiles cleanly (weighted max for densities/overcast, normalized weighted average for tints, union of local FX layers) and assign the two fronts to offset upwind sky forecast slots (`-22°` and `+22°` around `-weather.heading`).

---

### 5.2 Sky Dome & Painterly Clouds (`sky_backdrop.gdshader`)

Rendered purely inside the `shader_type sky` backdrop (infinite distance, zero `far = 3000` clipping, visible across the entire sky hemisphere):

- **Two-Layer Painterly Cloud Canopy:**
  - Project `EYEDIR` onto a gentle dome plane (`uv = dir.xz / (max(dir.y, 0.0) + 0.22)`) so clouds feel huge overhead and compress naturally in perspective toward the horizon.
  - Sample two scrolling seamless noise/cloud textures extracted from `All In 1 Vfx Toolkit/Noise/` (broad cumulus shape layer + fine wispy erosion detail) advected along `wind_dir * wind_speed * TIME`, sheared along `wind_dir` when `cloud_shear > 0` (Cyclone).
  - Smooth horizon fade (`smoothstep(0.0, 0.08, dir.y)`) so clouds melt seamlessly into the atmospheric horizon band.
- **BotW Directional Cloud Shading (4-Stop Art-Directed Palette per `EnvPalette` / `baglclwd`):**
  - Compute fake cloud thickness/self-shadowing by taking one offset texture tap toward the dominant celestial light (`LIGHT0_DIRECTION` by day, `LIGHT1_DIRECTION` by night).
  - Blend explicit art-directed **shadow underside** (`ColorShadow`), **mid body** (`ColorBase`), **sunlit crown** (`ColorHilight`), and **warm backlit Mie rim** (`g = 0.8`)—matching the dark sage undersides + golden crowns of BotW dawn (`EnvPalette_0`, Ref 2) and clear-day cumulus (Ref 4)—and dissolve smoothly into the exact same horizon fog (`-5..300 m`) so sky and ocean horizon share zero seam.
  - Stars twinkle cleanly through gaps in clear night clouds (`(1.0 - cloud_alpha) * star_mask`).
- **Midday Upwind Forecast Horizons (All 8 Fronts):**
  Each front shapes a localized upwind sky band (azimuthal mask around slot direction, growing in height and opacity with `approach`) with a distinct, colorblind-friendly natural atmosphere—no 3D cartoon meshes:

| Front | Upwind Horizon Forecast Read (Midday → Dusk) | Active Night Air & Sky Mood |
|---|---|---|
| **Downpour (`rain`)** | Low, flat, dense slate-blue cloud shelf with a soft dark vertical rain-curtain wash touching the sea | Heavy brooding overcast; thick humid sage-slate air (Ref 1); delicate rain + water mist |
| **Thunderstorm (`thunder`)** | Tall dark indigo-charcoal anvil cloud mass towering above a dark rain foot, flickering internally with soft distant sheet-lightning flashes | Very dark bruised storm deck; humid sage-slate air lit by branching pale-gold bolts (Ref 1) |
| **Cold Snap (`cold`)** | Pale glacial steel-blue/white cloud wall with a crisp luminous icy mist band hugging the horizon | Crisp lavender/steel-blue freezing air (Ref 3); low wind-driven spindrift + fine snow |
| **Cyclone (`wind`)** | High, fast-sheared, diagonally swept ochre-cream cloud bands streaking across the upwind sky | Fast-racing streaked clouds; strong airborne sea-spray & dust gusts leaning visibly downwind |
| **Heatwave (`heat`)** | Wide, blistering golden-amber sun-haze dome thickening the upwind horizon while clearing overhead clouds | Clear scorching amber-gold sky; shimmering heat-haze distortion & rising dry dust motes |
| **Fog (`fog`)** | Level, opaque pearl-grey/white mist bank swallowing the sea horizon cleanly | PEAK-style claustrophobic dense cool-white fog wrapping silhouettes (`Sight.reach`) |
| **Storm Debris (`debris`)** | Heavy dark umber-slate ash-cloud bank with soft dark diagonal fall-streaks underneath | Oppressive amber-charcoal storm sky; drifting dark ash motes + telegraphed falling wreckage |
| **Surge (`surge`)** | Low, churning deep toxic-teal vapor wall rolling across the upwind sea surface | Dark brooding teal-indigo sky; dense scalding charcoal-amber steam boiling off low roofs & floodwater |

---

### 5.3 Post-Cel "Feel of Air" (`AtmosphereEffect`, `atmosphere.glsl` & `atmosphere_fog.gdshaderinc`)

**Location:** `game/look/atmosphere/atmosphere_effect.gd`, `game/look/atmosphere/atmosphere.glsl`, and shared `game/look/atmosphere/atmosphere_fog.gdshaderinc`. Registered in `city_world.tscn`'s `Compositor` at `PRE_TRANSPARENT` immediately after `CelEffect` and before `VoxelSceneColorEffect`.

- **Pipeline & Performance:**
  - Single compute dispatch (`8×8` workgroups) reading the post-cel opaque color buffer + reverse-Z depth buffer (using the same `RenderingDevice` pattern as `CelEffect` and `VoxelUnderwaterEffect`).
  - Only takes a color-buffer snapshot (reusing `scene_color.glsl`) when `heat_shimmer > 0.001` so non-Heatwave frames pay zero extra copy bandwidth.
  - Skips execution completely when `underwater.is_underwater()` is true or in headless mode.
  - Running at `PRE_TRANSPARENT` guarantees: (a) `VoxelSceneColorEffect` captures already-fogged distant silhouettes for accurate water reflections, (b) close transparents (`Flames`, `LightningBolt`, `LocalWeatherFx`, `Pickup` wisps/labels) are never erroneously fogged or heat-warped at background terrain depth, and (c) transparent water and distant POI plumes evaluate the exact same analytical fog math at their own true 3D depth via `atmosphere_fog.gdshaderinc` (driven by global shader uniforms pushed once per frame by `AtmosphereDirector`).
- **Shader Math (Shared Between `atmosphere.glsl` and `atmosphere_fog.gdshaderinc`):**
  1. **World Position & Ray:** Reconstruct view ray `ray_dir` and world distance `d` from reverse-Z depth using inverse view-projection matrix pushed in uniform/push constants. Sky pixels (`depth == 0.0`) skip distance fog (receiving only optional subtle sun-glare / heat-shimmer).
  2. **Heat Shimmer Refraction (Heatwave only, inside `atmosphere.glsl`):** Sample a scrolling tiling distortion normal map (from `All In 1 Vfx Toolkit/Distortion Normal Maps/`) scaled by `heat_shimmer * smoothstep(8.0, 90.0, d) * height_mask`, offsetting the snapshot UV by at most a few pixels so distant towers and horizon visibly waver in the heat without warping close foreground VFX or labels.
  3. **BotW 3-Band Fog + HDR `YFog` (Grounded in `master_field.baglenv` & `normal.bwinfo`):**
     - **Near Air Veil (`fog_inner`, `~5–20 m`, subtle `~2–4%` max alpha):** Gives even close foreground geometry a subtle whisper of ambient air so nothing feels dry or pasted onto the background.
     - **Mid Scattering Air (`fog_scatter`, starts at camera `-5 m` → `~300 m`, cool luminous sage/aqua/blue tint):** Wraps foreground and midground in tangible moisture/cool air (`~10%` clear → `~40%` rain/cold).
     - **Aerial Perspective (`fog_world`, `~20 m` → `~300–600 m`):** Pulls distant islands, towers, and ocean smoothly into the horizon/sky palette so near/mid/far silhouettes layer cleanly (Refs 2 & 4).
     - **HDR Height Fog (`YFog`, anchored to `flood_level`, `YFogStart = 20 m → YFogEnd = 160 m`, dropping toward `0 m` in storms/cold):** Analytical exponential height integral using **HDR linear mist colors (`> 1.0` in morning/dawn/humid states)** so low sea/valley mist catches warm bloom and glows with sunlit air instead of turning muddy grey, while clearing cleanly as the player climbs high towers.
  4. **Dynamic Mie Forward Sun-Scattering (`g = 0.8` per `master_field.bksky`):** Compute tight Henyey-Greenstein phase (`g ≈ 0.8`) around `sun_dir` (and gentle moon glow at night), ramping strongly at dawn/dusk (`~8–10×` noon, matching `normal.bwinfo`'s `12 → 128` curve) and doubling under humid storms—producing BotW's glowing golden morning air around ridges (Ref 2) and luminous humid storm light (Ref 1).
  5. **Scrolling Cloud Shadows & Hemisphere Air Bounce (Inside `atmosphere.glsl` + [voxel_terrain_cel.gdshader](../../../game/look/cel/voxel_terrain_cel.gdshader)):**
     - Project a soft, scrolling world-XZ cloud shadow pattern (`~0.84–1.0` light attenuation on upward-facing lit terrain, synced to sky-dome cloud wind and scaled by `cloud_shadow_strength`, matching BotW's `shadowTex_Projector` / `uking_dynamic_cloud_ratio`).
     - In [voxel_terrain_cel.gdshader](../../../game/look/cel/voxel_terrain_cel.gdshader)'s existing `VOXEL_FRAGMENT_HOOK`, add two lightweight global uniforms pushed by `AtmosphereDirector`: (a) subtle hemisphere fill (`sky` vs `ground` bounce by `n.y`), and (b) **global rain wetness** (`atmo_rain_wetness`, matching `uking_dynamic_rain_ratio`): sky-facing surfaces darken slightly (`~0.72×`) and drop roughness (`<= 0.22`) during `rain`/`thunder`/`surge`, automatically triggering the shader's existing SSR sky/scene reflections so wet rocks and roofs gleam visibly in storms (Ref 1)!
  6. **Weather Air Presets:** Moisture haze (luminous sage-slate + gleaming wet terrain in Rain/Thunder), Cold chill (crisp steel-blue/lavender `YFog` right down to `0 m` in Cold Snap, Ref 3), Fog bank (PEAK-style dense close-range whiteout matching `Sight.reach`), Heatwave (golden-amber air tint + scrolling normal-map UV refraction shimmer weighted by distance & low altitude so distant towers visibly ripple in the heat!).

---

### 5.4 Shared Textured Weather FX Kit (`LocalWeatherFx` & `DebrisVfx`)

Deletes `game/look/weather/fronts/*`, `ambient_clouds.gd`, `wind_ribbons.gd`, `cloud_meshes.gd`, and all 16 old procedural shaders. Replaces them with a lean, cohesive set of **authored-texture** effects driven by `AtmosphereDirector`:

- **Curated Textures (`game/look/atmosphere/textures/`):** Extracted from `All In 1 Vfx Toolkit v2.1.unitypackage`:
  - Seamless painterly cloud/smoke/mist noise maps (`Noise/`) for sky clouds and alpha-erosion shaders.
  - Soft cloud/smoke/mist puff sprites (`Shapes/`) for mist, smoke plumes, spindrift, and steam.
  - Soft droplet/streak/spark/snow sprites (`Shapes/` & `Trails/`) for rain, snow, wind dust/spray, and lightning trails.
  - Tiling wavy distortion normal map (`Distortion Normal Maps/`) for Heatwave shimmer.
- **Core Reusable Shaders (zero hard `step()` cutouts):**
  1. **`soft_mist.gdshader`:** Soft textured billboard with noise-driven alpha erosion (BotW technique—dissolves organically instead of fading uniformly), **depth-buffer soft-particle fade** (never hard-clips into terrain or water), waterline clip, `WeatherShelter` optional roof clip, and full analytical atmospheric fog at each puff's own 3D world position via `atmosphere_fog.gdshaderinc` (so distant POI plumes blend into the air smoothly with zero horizon split or double-fogging).
  2. **`soft_streak.gdshader`:** Velocity-aligned soft textured streak/mote particle with roof-height shelter masking (`WeatherShelter.roof_height_tex`), waterline clip, near-camera fade, and atmospheric fog/lighting tint via `atmosphere_fog.gdshaderinc`.
- **Local Weather Layers (enabled & scaled by active `WeatherProfile` × `ramp` × `squall_intensity` × `altitude_factor`):**
  - **Rain (`rain`, `thunder`):** Fine, hair-thin translucent streaks (`soft_streak.gdshader`, `~500` particles slanted along wind) + delicate expanding water/roof splash rings + **soft white ground/water mist puffs** (`soft_mist.gdshader`) drifting low over wet surfaces (Ref 1). Suppressed under roofs via `WeatherShelter`.
  - **Cold / Blizzard (`cold`):** Small, soft drifting snowflakes (never hexagons) + **low, fast wind-driven spindrift mist sheets** (`soft_mist.gdshader`) skimming across roofs and ledges (Ref 3) that intensify sharply during squalls (PEAK-style blizzard pressure). Suppressed under roofs/leeward shelter.
  - **Wind / Cyclone (`wind` + light ambient breeze):** Replaces awkward white macaroni `WindRibbons` with subtle, fast-moving translucent **airborne sea-spray & pale dust streaks/wisps** aligned with `wind_dir`—barely noticeable in calm breezes, unmistakable rushing sheets in Cyclone squalls while leeward safe pockets stay visibly calm!
  - **Fog (`fog`):** Slow, large, ultra-soft drifting mist puffs (`soft_mist.gdshader`) rolling lazily past the camera to give tactile parallax inside the thick `AtmosphereEffect` fog bank.
  - **Thunderstorm (`thunder`):** Refines [lightning_bolt.gd](../../../game/look/weather/lightning_bolt.gd) with authored jagged lightning trail texture, delicate branching side tendrils, crisp luminous pale-gold/white core (Ref 1), subtle ground static crackle telegraph during `STRIKE_TELEGRAPH = 2.0 s`, and a soft illuminated mist flash on impact (`pulse_flash()`).
  - **Heatwave (`heat`):** Sparse, slow-rising warm golden dust/ember motes in addition to `AtmosphereEffect`'s screen-space heat shimmer.
  - **Surge (`surge`):** Heavy, billowing dark charcoal-crimson steam puffs (`soft_mist.gdshader`) with subtle warm ember glow boiling upward from `flood_level` up to `SURGE_BAND = 12 m` (especially thick under low roofs), unmistakably distinct from clean white safe Steam Geysers.
  - **Storm Debris (`debris`):** Drifting dark ash motes in the air + `DebrisVfx` helper for [storm_debris.gd](../../../game/run/storm_debris.gd) (soft feathered dark expanding ground shadow telegraph, atmosphere-tinted tumbling debris chunk, and soft alpha-eroded dust impact burst).

---

### 5.5 Natural Atmospheric Notation for All 6 Major POIs (`PoiAtmosphere`)

**Location:** `game/look/atmosphere/poi_atmosphere.gd` (owned/updated by `AtmosphereDirector`, fed by `city.generator.get_pois()` and `city.landmarks.plan` on `city` ready / `landmarks.lay()`). Replaces the old `_make_plume()` sphere-stack code in `game/world/landmarks.gd`.

- **Shared Rules:**
  - Spawned immediately from city layout (`plan` + `get_pois()`), completely independent of `Loot.NEAR = 40 m`.
  - Every POI signature uses `soft_mist.gdshader` (authored puff + noise erosion + depth soft-fade) and reads `AtmosphereState` each tick so plumes **tilt and drift with the global wind**, catch dawn/dusk/moonlight tinting, and blend naturally into `AtmosphereEffect`'s aerial perspective.
  - **Flood Submergence:** Checked on a `0.5 s` timer. Landmark-tied signatures (`ship` boiler, `wall` cryo, `island` embers) permanently fade out and stop once `flood.level > core.y + Landmark.CORE`. Structural POI signatures (`island` surf mist, `ruin_cluster` canyon mist) fade out once `flood.level` submerges the POI's active band.
  - **Batched Performance:** Render puffs across all POIs via shared-material `MultiMeshInstance3D` pools (grouped by 2–3 material variants: dark soot smoke, bright/pale mist-cloud, warm hearth smoke), costing only a handful of draw calls for the entire archipelago.

| Major POI Archetype | Natural / Atmospheric Signature | Visual Read & Range | Flood Behavior |
|---|---|---|---|
| **Smoldering Freighters (`ship` / `boiler`)** | Tall, dense, wind-bent **dark soot smoke column** rising `55–70 m` above the boiler (`3 m → 16 m` billowing taper, Death Mountain style) with a subtle warm furnace underglow right at the base | Unmistakable dark vertical-tilted plume against any sky, readable out to **`650 m+`** | Permanently extinguishes when boiler core floods (`flood.level > at.y + CORE`) |
| **Fractured Seawalls (`wall` / `cryo`)** | Broad **cascading pale-glacial frost vapor** spilling downward off the cryo-vault / upper wall face and pooling into a cold mist shelf along the waterline | Clearly shows freezing air pouring off the monumental wall, readable out to **`600 m`** | Dissipates permanently when cryo core floods |
| **The Beacon Spire (`spire` / `mast`)** | Brooding localized **storm-mist collar** slowly churning around the `215–290 m` upper crown, lit intermittently from within by localized branching **static arcs** | High-altitude stormy crown readable across the entire archipelago (**`850 m+`**) | Upper crown survives all 5 nights (arcs stop if mast ever floods) |
| **Storm-Suspended Floating Islands (`floating_island`)** | Soft, wide **sunlit cloud/mist halo** cradling the underside (`135–195 m`) with wispy downwind cloud tails | Separates floating islands unmistakably from skyline ruins in silhouette and color, readable out to **`750 m`** | Survives all 5 nights |
| **Sunken Islands (`island` / `embers`)** | Subtle **coastal surf-mist ring** hugging the waterline on every island, PLUS a slender rising **warm hearth-smoke wisp** (`25–30 m` tall, BotW campfire style) on the 1-in-3 ember islands | Low islands separate crisply from open water; ember islands hint at early fire sources (**`400 m`**) | Ember smoke dies when embers flood; surf mist fades when island crest drowns |
| **Skyline Ruin Clusters (`ruin_cluster`)** | Soft, slow-drifting **urban canyon mist pools** hovering at mid-height (`~25–55 m`) between the leaning towers, catching sunlit scattering | Gives ruin clusters layered atmospheric depth distinct from background filler skyline (**`550 m`**) | Fades out as Day-3 flood submerges the cluster |

---

## 6. What's Left to the Builder

- **Exact Texture Selection & Extraction:** Visually inspect candidate sprites inside `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (`Noise/`, `Shapes/`, `Trails/`, `Distortion Normal Maps/`), pick the ~15–22 cleanest painterly assets, downscale to `<= 512×512`, and save them into `game/look/atmosphere/textures/`.
- **In-Engine Look Calibration:** Tune shader curves (cloud FBM octaves/speeds, height-fog density & falloff, Mie `g` anisotropy, heat-shimmer pixel amplitude, POI puff counts/scales/alphas) visually across Morning, Noon, Dusk, Night, and all 8 weather fronts using `Creative` mode or `tools/play/play.sh` screenshots.
- **Clean Removal & Wiring:** Delete obsolete `ddf70fa` weather files (`game/look/weather/fronts/*`, `ambient_clouds.gd`, `wind_ribbons.gd`, `cloud_meshes.gd`, old procedural shaders, old `sky.gd`), register global atmosphere shader parameters in `project.godot` (for `atmosphere_fog.gdshaderinc`), update `main.tscn`, `main.gd`, `city_world.tscn`, `flood_material.tres`, `underwater.gd`, `weather.gd`, `storm_debris.gd`, and `landmarks.gd`, and sync `docs/design-docs/world-readability.md` to match the shipped system.
