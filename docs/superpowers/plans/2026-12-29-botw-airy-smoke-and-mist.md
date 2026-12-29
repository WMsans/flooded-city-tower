# BotW-Style Airy Smoke & Mist Optimization Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eliminate the "individual puffs" look across every smoke and mist system in the game (plus upgrade Steam Geysers off spheres and add pooled smoke to burning voxels) by adopting *Breath of the Wild*'s `Effect_Smoke` architecture: analytic radial Gaussian envelopes, dual-scrolling seamless cloud/wisp textures in unrotated flow space, curl normal-map UV warping, world-space directional sun/sky lighting, and 3D curl-noise turbulence.

**Architecture:** Extract 4 seamless `256×256` textures from `All In 1 Vfx Toolkit v2.1.unitypackage`, rebuild the single shared `soft_mist.gdshader` around BotW's `Effect_Smoke` combiner (preserving `use_gaussian_envelope = 0.0` for `SiphonVfx` water splashes), then migrate all consumers (`PoiAtmosphere`, `LocalWeatherFx`, `Geyser`, `VoxelFlames` + new `FireSmoke` pool, `DebrisVfx`, `LightningBolt`, `SiphonVfx`) to overlapping low-contrast airy volumes with 3D curl turbulence and retire the 4 old round-blob puff textures.

**Tech Stack:** Godot 4.x (Forward Plus), GDScript, Godot Spatial Shaders (`.gdshader`), `GPUParticles3D` / `ParticleProcessMaterial` (3D curl `turbulence_enabled`), `MultiMeshInstance3D`, Python 3 + Pillow (one-time texture extraction), `tools/play/play.sh` visual verification.

**Spec:** [2026-12-29-botw-airy-smoke-and-mist-design.md](../specs/2026-12-29-botw-airy-smoke-and-mist-design.md)

## Global Constraints

- **No tests are allowed in this repository (`AGENTS.md`):** Do not create, restore, or run automated tests, and do not add a `tests/` directory. Verify every task with Godot `--headless --quit` parse/import checks, grep reference checks, and live screenshot inspection via `tools/play/play.sh`.
- **Zero Nintendo assets copied:** Extract textures strictly from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (`<= 256×256` PNGs).
- **Zero new `project.godot` shader globals:** Consume only existing `atmo_*` globals already pushed by `AtmosphereState.push_shader_globals()` (`atmo_sun_dir`, `atmo_fog_*`, `atmo_yfog_*`, `atmo_sun_scatter_color`, `atmo_mie_g`).
- **Preserve gameplay contracts:** Do not alter `Geyser` physics/lift/wetting/`LIFE = 2.5 s`, `Weather` damage/schedules, `Sight`/`Haze` line-of-sight math, `VoxelFlames` burning-point cadence, or `PoiAtmosphere` visibility ranges and `0.5 s` flood submergence.
- **M1 performance budget:** Keep `PoiAtmosphere` inside its 3 batched `MultiMeshInstance3D` draw calls, cap `VoxelFlames` `FireSmoke` tightly (`amount = 144`, `1.2 m` cell thinning, max 12 emissions/tick), and keep total atmosphere overhead within the `64 fps` `DynamicResolution` budget.
- **Headless / `flat_room` / `white_room` safety:** Guard `DisplayServer.get_name() == "headless"` on new/upgraded `GPUParticles3D` builders and handle `atmosphere == null` cleanly.

## Review Focus

1. **`SiphonVfx._splash_fx` regression:** Because `soft_mist.gdshader` defaults `use_gaussian_envelope = 1.0`, `_splash_fx` must explicitly set `use_gaussian_envelope = 0.0` so `water_splash.png` keeps its sharp splash silhouette instead of blurring into a Gaussian disc. *(Verified in Task 2 & Task 6)*
2. **Spinning-quad lighting & flow lock:** Billboards with `rotate_by_phase = 1.0` or `spin_speed != 0.0` must evaluate scrolling noise UVs and the soft dome lighting normal in unrotated camera/world coordinates so vapor flows upward/downwind consistently and sunlit tops never flip upside-down as quads rotate. *(Verified in Task 2 & Task 7)*
3. **Large-fire overdraw & pooling cap (`VoxelFlames`):** When dense structures burn (up to 96 burning points per tick), `FireSmoke` must reuse `VoxelFlames`'s existing `get_burning_points()` array on a `0.22 s` tick, deduplicate into `1.2 m` grid cells, and cap emissions to 12/tick (`amount = 144`) so fires stay airy without blinding whiteout or frame drops. *(Verified in Task 5 & Task 7)*
4. **Standalone / headless safety (`atmosphere == null`):** `Geyser` spawned in `white_room.tscn`, `VoxelFlames` without `AtmosphereDirector`, and `--headless --quit` runs must emit zero script/shader errors and fall back cleanly to calm daylight values. *(Verified in Task 5 & Task 7)*
5. **Nighttime & flood-clip continuity:** At night, `PoiAtmosphere`, `Geyser`, and `VoxelFlames` smoke must dim naturally without glowing daytime-white plumes at midnight, clip cleanly at `flood_y`, and permanently extinguish drowned POI boilers/embers/cryo. *(Verified in Task 3, Task 5 & Task 7)*

---

### Task 1: Extract Seamless Cloud, Wisp & Curl Textures from `All In 1 Vfx Toolkit`

**Files:**
- Create: `game/look/atmosphere/textures/billow_noise_soft.png`
- Create: `game/look/atmosphere/textures/wisp_noise_a.png`
- Create: `game/look/atmosphere/textures/wisp_noise_b.png`
- Create: `game/look/atmosphere/textures/smoke_curl_normal.png`

**Interfaces:**
- Consumes: `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (read-only tar.gz)
- Produces: 4 seamless `256×256` PNG textures imported by Godot under `res://game/look/atmosphere/textures/`:
  - `billow_noise_soft.png` (`Textures/Noise/Noise40.png`)
  - `wisp_noise_a.png` (`Textures/Noise/Noise10.png`)
  - `wisp_noise_b.png` (`Textures/Noise/Noise60.png`)
  - `smoke_curl_normal.png` (`Textures/Distortion Normal Maps/DistortionNoise1.png`)

- [ ] **Step 1: Extract and resize the 4 textures to `256×256` PNG**

Run a one-off Python script (using Pillow `Image.LANCZOS`) reading `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` to extract:
- `Noise/Noise40.png` → `game/look/atmosphere/textures/billow_noise_soft.png` (RGB/L, `256×256`)
- `Noise/Noise10.png` → `game/look/atmosphere/textures/wisp_noise_a.png` (RGB/L, `256×256`)
- `Noise/Noise60.png` → `game/look/atmosphere/textures/wisp_noise_b.png` (RGB/L, `256×256`)
- `Distortion Normal Maps/DistortionNoise1.png` → `game/look/atmosphere/textures/smoke_curl_normal.png` (RGB, `256×256`)

- [ ] **Step 2: Visually verify the 4 extracted PNGs & confirm Godot import**

Inspect the 4 saved PNGs with `read_file` to confirm clean seamless content and expected normal-map channels on `smoke_curl_normal.png`, then run:
`godot --headless --path . --import --quit`
Expected: Exit 0, zero import errors, `.import` files created for all 4 new PNGs.

- [ ] **Step 3: Commit**

```bash
git add game/look/atmosphere/textures/billow_noise_soft.png* \
        game/look/atmosphere/textures/wisp_noise_a.png* \
        game/look/atmosphere/textures/wisp_noise_b.png* \
        game/look/atmosphere/textures/smoke_curl_normal.png*
git commit -m "assets(atmosphere): extract seamless billow, wisp, and curl textures for BotW smoke"
```

---

### Task 2: Rebuild `soft_mist.gdshader` to BotW `Effect_Smoke` Architecture

**Files:**
- Modify: `game/look/atmosphere/shaders/soft_mist.gdshader`

**Interfaces:**
- Consumes: `res://game/look/atmosphere/atmosphere_fog.gdshaderinc` (`atmo_sun_dir`, `atmo_apply_fog`)
- Produces: Rebuilt `soft_mist.gdshader` supporting both `MultiMeshInstance3D` (`use_instance_custom = 1.0`, `INSTANCE_CUSTOM = vec4(phase, erosion, tint_mix, alpha_mul)`) and `GPUParticles3D` (`use_instance_custom = 0.0`, `INSTANCE_CUSTOM.xy = (phase, age)`, `COLOR = fade/color ramp`), with uniforms:
  - Envelope: `use_gaussian_envelope = 1.0`, `envelope_power = 2.4`, `puff_tex` (used when `use_gaussian_envelope <= 0.5`)
  - Layer 1: `noise_tex` (`repeat_enable`), `noise_scale = 1.05`, `scroll_speed = vec2(0.03, -0.09)`, `noise_influence = 0.72`
  - Layer 2: `detail_tex` (`repeat_enable`), `detail_scale = 0.70`, `detail_scroll = vec2(-0.02, -0.055)`, `detail_influence = 0.55`
  - Curl warp: `curl_tex` (`repeat_enable`), `curl_scale = 0.85`, `curl_scroll = vec2(0.015, -0.04)`, `warp_strength = 0.065`
  - Erosion: `erode_amount = 0.04`, `erode_strength = 0.42`, `erode_softness = 0.52`
  - Lighting & color: `base_color`, `lit_color`, `rim_color`, `rim_strength = 0.20`, `sun_lit_weight = 0.60`, `backscatter_strength = 0.22`, `opacity = 0.42`, `emissive_gain = 1.0`, `tint_mix_base = 0.0`
  - Billboard & clips: `use_instance_custom`, `spin_speed`, `rotate_by_phase`, `soft_fade_dist`, `near_fade_start`, `near_fade_end`, `flood_y`, `water_fade_dist`, `use_shelter`, `roof_height_tex`, `grid_origin_xz`, `grid_span`

- [ ] **Step 1: Implement unrotated flow/lighting varyings and BotW 3-layer combiner in `soft_mist.gdshader`**

Update `vertex()` and `fragment()` in `game/look/atmosphere/shaders/soft_mist.gdshader`:
1. In `vertex()`, keep camera-facing rotated billboard `r = cam_right * ca + cam_up * sa`, `u = -cam_right * sa + cam_up * ca`, and compute unrotated local quad UV `v_unrot_uv`:
   - Take local centered quad coord `vec2 q = UV * 2.0 - 1.0;` (where `+X` is quad right, `-Y` is quad up in Godot `QuadMesh`), rotate `(q.x, -q.y)` by `+ang` back into camera screen space (`bx = q.x * ca - (-q.y) * sa`, `by = q.x * sa + (-q.y) * ca`), and store `v_unrot_uv = vec2(bx * 0.5 + 0.5, 0.5 - by * 0.5)` and `v_dome_xy = vec2(bx, by)`.
   - Project `normalize(atmo_sun_dir)` and `vec3(0.0, 1.0, 0.0)` into `(cam_right, cam_up, cam_fwd)` as `v_sun_local` and `v_up_local` (guarding zero-length `atmo_sun_dir` with fallback `vec3(0.0, 1.0, 0.0)`).
2. In `fragment()`:
   - Keep `flood_y` and `use_shelter` (`roof_height_at`) early discards unchanged.
   - Compute `env`: when `use_gaussian_envelope > 0.5`, evaluate `vec2 p = UV * 2.0 - 1.0; float r2 = dot(p, p); float env = exp(-r2 * envelope_power) * smoothstep(1.0, 0.18, sqrt(r2));`; otherwise `float env = texture(puff_tex, UV).a;`.
   - Evaluate curl warp from `curl_tex` using `v_unrot_uv * curl_scale + curl_scroll * TIME + vec2(v_phase * 0.29, v_phase * 0.53)` (`warp = (curl.rg * 2.0 - 1.0) * warp_strength * mix(0.65, 1.35, v_erosion)`).
   - Sample `n1` from `noise_tex` (`v_unrot_uv * noise_scale + scroll_speed * TIME + phase1 + warp`) and `n2` from `detail_tex` (`v_unrot_uv * detail_scale + detail_scroll * TIME + phase2 - warp * 0.55`).
   - Combine `cloud = mix(1.0, n1, clamp(noise_influence, 0.0, 1.0)) * mix(1.0, n2, clamp(detail_influence, 0.0, 1.0))` and erode smoothly: `mask = smoothstep(erode, erode + max(erode_softness, 0.10), env * cloud)`.
   - Keep existing `near_fade`, `water_fade`, and reverse-Z `soft_depth` calculations.
   - Compute world-space soft-wrap dome lighting from `v_dome_xy` perturbed subtly by `(n1 - 0.5, n2 - 0.5) * 0.24`:
     `n_cam = normalize(vec3(v_dome_xy.x + (n1 - 0.5) * 0.24, v_dome_xy.y + (n2 - 0.5) * 0.24, 0.82))`,
     `sun_wrap = clamp(dot(n_cam, v_sun_local) * 0.5 + 0.5, 0.0, 1.0)`,
     `sky_wrap = clamp(dot(n_cam, v_up_local) * 0.5 + 0.5, 0.0, 1.0)`,
     `lit_k = clamp(mix(sky_wrap, sun_wrap, clamp(sun_lit_weight, 0.0, 1.0)) * 0.78 + v_tint_mix * 0.22, 0.0, 1.0)`,
     `col = mix(base_color, lit_color, smoothstep(0.08, 0.92, lit_k))`.
   - Add rim + forward sun backscatter (`pow(max(dot(ray_dir, sdir), 0.0), 3.0) * backscatter_strength`), multiply by `COLOR.rgb * max(emissive_gain, 0.0)`, and apply `atmo_apply_fog(col, v_world_pos, CAMERA_POSITION_WORLD)`.
   - Remove `use_puff_rgb` multiplication completely so no caller can inject blotchy RGB contrast.

- [ ] **Step 2: Verify shader compiles with zero warnings/errors in Godot**

Run: `godot --headless --path . --quit` (and verify no shader parse errors appear in stdout/stderr when loading `game/main.tscn`).
Expected: Exit 0, zero shader compilation or uniform errors.

- [ ] **Step 3: Commit**

```bash
git add game/look/atmosphere/shaders/soft_mist.gdshader
git commit -m "feat(atmosphere): rebuild soft_mist.gdshader on BotW Effect_Smoke Gaussian + dual-noise pipeline"
```

---

### Task 3: Upgrade All 6 POI Signatures in `poi_atmosphere.gd`

**Files:**
- Modify: `game/look/atmosphere/poi_atmosphere.gd`

**Interfaces:**
- Consumes: Task 1 textures (`billow_noise_soft.png`, `wisp_noise_a.png`, `wisp_noise_b.png`, `smoke_curl_normal.png`, `cloud_noise_a.png`) and Task 2 `soft_mist.gdshader` uniforms (`use_gaussian_envelope`, `detail_tex`, `detail_scale`, `detail_scroll`, `detail_influence`, `curl_tex`, `curl_scale`, `curl_scroll`, `warp_strength`, `sun_lit_weight`, `backscatter_strength`).
- Produces: Same public API (`lay(city: CityWorld)`, `update_state(s: AtmosphereState)`, `clear()`) and same 3 batched `MultiMeshInstance3D` pools (`PoiSootSmoke`, `PoiPaleMist`, `PoiStormCollar`), with upgraded airy overlap, analytic 3D curl-like drift, and BotW palettes.

- [ ] **Step 1: Swap POI pool textures, material setup, and puff count constants**

In `game/look/atmosphere/poi_atmosphere.gd`:
1. Replace `TEX_SMOKE_A`, `TEX_SMOKE_B`, `TEX_MIST_A`, `TEX_NOISE_B` preloads with `TEX_BILLOW_SOFT` (`billow_noise_soft.png`), `TEX_WISP_A` (`wisp_noise_a.png`), `TEX_WISP_B` (`wisp_noise_b.png`), `TEX_CURL` (`smoke_curl_normal.png`), keeping `TEX_NOISE_A` (`cloud_noise_a.png`).
2. Update puff count constants per spec §5.3:
   - `BOILER_PUFFS := 32`, `EMBERS_PUFFS := 18`, `CRYO_PUFFS := 34`, `FLOATING_PUFFS := 24`, `SURF_PUFFS := 14`, `RUIN_PUFFS := 16`, `SPIRE_PUFFS := 28`.
3. Update `_make_mist_mat(...)` to configure `use_gaussian_envelope = 1.0`, `envelope_power = 2.35`, `noise_tex`, `detail_tex`, `curl_tex`, `scroll_speed`, `detail_scroll`, `warp_strength`, `erode_softness = 0.54..0.62`, `soft_fade_dist`, `sun_lit_weight = 0.62`, `backscatter_strength = 0.22`, and drop `use_puff_rgb`:
   - `PoiSootSmoke`: `TEX_BILLOW_SOFT` + `TEX_WISP_B` + `TEX_CURL`, upward scroll `(0.02, -0.09)` / `(-0.015, -0.055)`, `opacity = 0.62`, `erode_softness = 0.56`, `soft_fade_dist = 6.0`, `warp_strength = 0.07`.
   - `PoiPaleMist`: `TEX_BILLOW_SOFT` + `TEX_WISP_A` + `TEX_CURL`, gentle drift `(0.03, 0.025)` / `(-0.02, 0.015)`, `opacity = 0.48`, `erode_softness = 0.60`, `soft_fade_dist = 7.5`, `warp_strength = 0.06`.
   - `PoiStormCollar`: `TEX_NOISE_A` + `TEX_WISP_A` + `TEX_CURL`, swirling scroll `(0.045, -0.025)` / `(-0.03, 0.02)`, `opacity = 0.54`, `erode_softness = 0.58`, `soft_fade_dist = 10.0`, `warp_strength = 0.08`.

- [ ] **Step 2: Add analytic 3D curl-like drift helper and recalibrate all 6 POI update loops**

Add `static func _curl_drift(t_time: float, phase: float, freq: float, amp: float, wind_xz: Vector3, wind_perp: Vector3) -> Vector3` computing a cheap two-octave phase-offset 3D displacement along `(wind_perp, UP, wind_xz)` so plumes and halos undulate organically.
Update `_update_smoke_pool()`, `_update_mist_pool()`, and `_update_storm_pool()` with the exact spec §5.3 scales, per-puff alphas, and low-contrast palettes (preserving nighttime daylight dimming and `0.5 s` flood submergence — Review Focus #5):
- `BOILER`: scale `5.0 → 26.0 m`, peak alpha `0.42`, charcoal `(0.18, 0.19, 0.22)` → sunlit taupe `(0.48, 0.46, 0.44)` scaled smoothly by `daylight`, warm furnace glow on `t < 0.22`.
- `EMBERS`: scale `2.2 → 9.5 m`, peak alpha `0.34`, BotW campfire ramp (dark warm soot at base `t < 0.24` → creamy beige `(0.82, 0.84, 0.74)` modulated by `day_tint`/`daylight`).
- `CRYO`: scale `11.0 → 24.0 m`, peak alpha `0.34`.
- `FLOATING`: scale `18.0 → 34.0 m`, peak alpha `0.26`.
- `SURF`: scale `8.0 → 16.0 m`, peak alpha `0.22`.
- `RUIN`: scale `18.0 → 34.0 m`, peak alpha `0.20`.
- `SPIRE`: scale `28.0 → 46.0 m`, peak alpha `0.36`.

- [ ] **Step 3: Verify headless parse and zero errors**

Run: `godot --headless --path . --quit`
Expected: Exit 0, zero script or preload errors.

- [ ] **Step 4: Commit**

```bash
git add game/look/atmosphere/poi_atmosphere.gd
git commit -m "feat(atmosphere): upgrade all 6 POI smoke and mist pools to airy BotW overlap and curl drift"
```

---

### Task 4: Upgrade Local Weather Mist & Steam in `local_weather_fx.gd`

**Files:**
- Modify: `game/look/atmosphere/local_weather_fx.gd`

**Interfaces:**
- Consumes: Task 1 textures (`billow_noise_soft.png`, `wisp_noise_a.png`, `wisp_noise_b.png`, `smoke_curl_normal.png`), Task 2 `soft_mist.gdshader`.
- Produces: Same `LocalWeatherFx` API (`update_state(s: AtmosphereState)`, `spawn_strike_telegraph(...)`, `spawn_strike_bolt(...)`, `clear()`), with all 4 mist/steam `GPUParticles3D` emitters upgraded to Gaussian envelope + dual-scrolling seamless noise + curl warp + 3D `turbulence_enabled` + expanding `scale_curve`.

- [ ] **Step 1: Update mist texture preloads, constants, `_make_mist_mat()`, and scale-growth helper**

In `game/look/atmosphere/local_weather_fx.gd`:
1. Replace `TEX_MIST_A`, `TEX_MIST_B`, `TEX_SMOKE_B`, `TEX_NOISE_A`, `TEX_NOISE_B` with `TEX_BILLOW_SOFT`, `TEX_WISP_A`, `TEX_WISP_B`, `TEX_CURL` (keeping `TEX_RAIN`, `TEX_SNOW`, `TEX_WISP`, `TEX_DUST`).
2. Update particle amount constants per spec §5.4:
   - `RAIN_MIST_AMOUNT := 56`, `SPINDRIFT_AMOUNT := 88`, `FOG_WISP_AMOUNT := 38`, `SURGE_STEAM_AMOUNT := 84`.
3. Add `static func _make_scale_curve(start_s: float, mid_s: float, end_s: float) -> CurveTexture` building a smooth expanding lifetime `CurveTexture`.
4. Update `_make_mist_mat(...)` to bind `use_gaussian_envelope = 1.0`, `envelope_power = 2.4`, `noise_tex`, `detail_tex`, `curl_tex`, `warp_strength`, `erode_softness = 0.56`, `soft_fade_dist`, `sun_lit_weight = 0.55`, `backscatter_strength = 0.20`.

- [ ] **Step 2: Configure all 4 local mist/steam emitters with 3D curl turbulence & BotW opacity calibration**

In `_ensure_built()` and `_update_*()`:
- `_rain_mist`: scales `6.5–11.5 m`, `scale_curve` (`0.7 → 1.15 → 1.45`), `turbulence_enabled = true` (`strength = 0.45`, `scale = 3.2`), `billow_noise_soft` + `wisp_noise_a`, `soft_fade_dist = 2.8`, runtime `opacity = clampf(0.13 * k, 0.0, 0.22)`.
- `_spindrift`: scales `5.0–9.5 m`, `scale_curve` (`0.65 → 1.1 → 1.45`), `turbulence_enabled = true` (`strength = 0.65`, `scale = 2.6`), `billow_noise_soft` + `wisp_noise_a`, `soft_fade_dist = 2.6`, runtime `opacity = clampf(0.22 * spk, 0.0, 0.38)`.
- `_fog_wisps`: scales `14.0–24.0 m`, `scale_curve` (`0.75 → 1.15 → 1.4`), `turbulence_enabled = true` (`strength = 0.30`, `scale = 4.5`), `billow_noise_soft` + `wisp_noise_a`, `soft_fade_dist = 4.5`, `near_fade_start = 2.0`, `near_fade_end = 6.5`, runtime `opacity = clampf(0.12 * k, 0.0, 0.22)`.
- `_surge_steam`: scales `5.5–10.5 m`, `scale_curve` (`0.65 → 1.2 → 1.55`), `turbulence_enabled = true` (`strength = 0.75`, `scale = 2.2`), `billow_noise_soft` + `wisp_noise_b` (upward scroll), `soft_fade_dist = 3.2`, brooding charcoal-crimson + warm ember rim, runtime `opacity = clampf(0.38 * k, 0.0, 0.54)`.
- Sync horizontal `scroll_speed.x` subtly with `wind_speed` / `squall` on `_spindrift` and `_rain_mist`.

- [ ] **Step 3: Verify headless parse and zero errors**

Run: `godot --headless --path . --quit`
Expected: Exit 0, zero script or preload errors.

- [ ] **Step 4: Commit**

```bash
git add game/look/atmosphere/local_weather_fx.gd
git commit -m "feat(atmosphere): upgrade local weather mist, spindrift, fog wisps, and surge steam with BotW curl turbulence"
```

---

### Task 5: Upgrade Steam Geysers (`geyser.gd`) & Add Pooled Burning-Voxel Smoke (`voxel_flames.gd` + `main.tscn`)

**Files:**
- Modify: `game/behaviours/geyser.gd`
- Modify: `game/look/voxel_flames.gd`
- Modify: `game/main.tscn`

**Interfaces:**
- Consumes: Task 1 textures (`billow_noise_soft.png`, `wisp_noise_a.png`, `wisp_noise_b.png`, `smoke_curl_normal.png`), Task 2 `soft_mist.gdshader`, `AtmosphereDirector.state` (optional `@export var atmosphere: AtmosphereDirector` on `VoxelFlames`, optional lookup on `Geyser`).
- Produces:
  - `Geyser` (`game/behaviours/geyser.gd`): same public API (`erupt(city, at, strength)`, `rigid_hits(...)`, `LIFE = 2.5 s`, identical physics), with `_build_column_particles()` now building a headless-safe BotW `GPUParticles3D` steam column (`_particles: GPUParticles3D`, stopping emission at `_age >= LIFE - 0.55`).
  - `VoxelFlames` (`game/look/voxel_flames.gd`): adds `@export var atmosphere: AtmosphereDirector` (wired to `NodePath("../Atmosphere")` in `game/main.tscn`) and a headless-safe companion child `GPUParticles3D` (`FireSmoke`, `amount = 144`, `lifetime = 2.8 s`, spatially thinned `1.2 m` cells on a `0.22 s` tick, max 12 emissions/tick).

- [ ] **Step 1: Replace `Geyser._build_column_particles()` spheres with a BotW turbulent steam `GPUParticles3D` column**

In `game/behaviours/geyser.gd`:
1. Preload `MIST_SHADER`, `TEX_BILLOW_SOFT`, `TEX_WISP_B`, `TEX_CURL`, and cache static `_steam_ramp: GradientTexture1D` and `_steam_scale: CurveTexture` (`1.2 → 2.4 → 3.6` smooth expansion).
2. Guard `if DisplayServer.get_name() == "headless": return` inside `_build_column_particles()` (Review Focus #4).
3. Build a `GPUParticles3D` (`amount = 48`, `lifetime = 1.25`, `local_coords = false`, `cast_shadow = OFF`) using `soft_mist.gdshader` (`use_gaussian_envelope = 1.0`, `envelope_power = 2.3`, `noise_tex = TEX_BILLOW_SOFT`, `detail_tex = TEX_WISP_B`, `curl_tex = TEX_CURL`, fast upward scroll `(0.02, -0.22)` / `(-0.015, -0.14)`, `warp_strength = 0.08`, `erode_softness = 0.52`, `soft_fade_dist = 1.8`, `near_fade_start = 0.5`, `near_fade_end = 1.8`, `opacity = 0.34`), with `ParticleProcessMaterial` (`EMISSION_SHAPE_BOX` `Vector3(RADIUS * 0.42, 0.3, RADIUS * 0.42)`, upward speed `HEIGHT / 1.35 .. HEIGHT / 0.95`, `turbulence_enabled = true`, `turbulence_noise_strength = 0.75`, `scale_min = 1.1`, `scale_max = 1.65`, `scale_curve = _get_steam_scale()`, `color_ramp = _get_steam_ramp()`).
4. Set `flood_y` from `city.flood.level` when available (`-1000000.0` fallback), dim `base_color`/`lit_color` cleanly when an `AtmosphereDirector` is present in the city's parent (fallback calm daylight `(0.76, 0.84, 0.90)` / `(0.96, 0.98, 1.0)` for `white_room.tscn` — Review Focus #4 & #5), and set `_particles.emitting = false` in `_physics_process()` once `_age >= LIFE - 0.55`.

- [ ] **Step 2: Add pooled BotW burning-voxel smoke (`FireSmoke`) to `voxel_flames.gd` and wire `$Atmosphere` in `main.tscn`**

In `game/look/voxel_flames.gd`:
1. Add `@export var atmosphere: AtmosphereDirector`, preloads (`MIST_SHADER`, `TEX_BILLOW_SOFT`, `TEX_WISP_A`, `TEX_CURL`), and constants `SMOKE_SAMPLE_SECONDS := 0.22`, `SMOKE_CELL := 1.2`, `SMOKE_MAX_PER_TICK := 12`, `SMOKE_AMOUNT := 144`, `SMOKE_LIFETIME := 2.8`.
2. In `_ready()`, if not headless, create child `GPUParticles3D` `FireSmoke` (`emitting = false`, `amount = SMOKE_AMOUNT`, `lifetime = SMOKE_LIFETIME`, `local_coords = false`, `cast_shadow = OFF`) with:
   - `soft_mist.gdshader` (`use_gaussian_envelope = 1.0`, `envelope_power = 2.35`, `noise_tex = TEX_BILLOW_SOFT`, `detail_tex = TEX_WISP_A`, `curl_tex = TEX_CURL`, `scroll_speed = Vector2(0.02, -0.11)`, `detail_scroll = Vector2(-0.015, -0.07)`, `warp_strength = 0.075`, `erode_amount = 0.04`, `erode_strength = 0.46`, `erode_softness = 0.56`, `opacity = 0.38`, `soft_fade_dist = 1.2`, `near_fade_start = 0.6`, `near_fade_end = 2.0`).
   - `ParticleProcessMaterial` (`turbulence_enabled = true`, `turbulence_noise_strength = 0.65`, `turbulence_noise_scale = 2.2`, `turbulence_influence_min = 0.2`, `turbulence_influence_max = 0.55`, `gravity = Vector3(0.0, 0.35, 0.0)`, `damping_min = 0.35`, `damping_max = 0.7`, `scale_min = 0.9`, `scale_max = 1.35`, expanding `scale_curve` `0.75 → 1.9 → 3.1`, and the spec §5.6 BotW soot-to-cream `color_ramp`).
3. In `_process(dt)`:
   - Keep the existing `SAMPLE_SECONDS` (`0.1 s`) `world.get_burning_points(box, MAX_POINTS)` call unchanged, storing the returned points array `pts`.
   - Advance `_smoke_clock += dt`; when `_smoke_clock >= SMOKE_SAMPLE_SECONDS` and `_smoke != null`:
     - Reset `_smoke_clock = 0.0`, update `_smoke.visibility_aabb = visibility_aabb`, and sync wind drift (`wind_xz * clampf(wind_speed * 0.22, 0.0, 3.8)`), `flood_y`, and daylight-modulated `base_color` / `lit_color` / `rim_color` from `atmosphere.state` (with calm daylight fallbacks when `atmosphere == null` — Review Focus #4 & #5).
     - Deduplicate `pts` via a `seen_cells: Dictionary = {}` keyed by `Vector3i(floori(p.x / SMOKE_CELL), floori(p.y / SMOKE_CELL), floori(p.z / SMOKE_CELL))`, emitting at most `SMOKE_MAX_PER_TICK` (`12`) particles at `p + Vector3(0.0, 0.5, 0.0)` with rising buoyancy + wind drift velocity (Review Focus #3).
4. In `game/main.tscn`, add `"atmosphere"` to `$Flames`'s `node_paths` and set `atmosphere = NodePath("../Atmosphere")`.

- [ ] **Step 3: Verify headless parse of `main.tscn` and `white_room.tscn`**

Run: `godot --headless --path . --quit`
Expected: Exit 0, zero script/scene errors.

- [ ] **Step 4: Commit**

```bash
git add game/behaviours/geyser.gd game/look/voxel_flames.gd game/main.tscn
git commit -m "feat(vfx): upgrade Steam Geysers off spheres and add pooled BotW smoke to burning voxels"
```

---

### Task 6: Upgrade Impact Bursts & Siphon Dust + Retire Old Circular Puff Textures

**Files:**
- Modify: `game/look/atmosphere/debris_vfx.gd`
- Modify: `game/look/atmosphere/lightning_bolt.gd`
- Modify: `game/look/siphon_vfx.gd`
- Delete: `game/look/atmosphere/textures/smoke_puff_a.png` (+ `.import`)
- Delete: `game/look/atmosphere/textures/smoke_puff_b.png` (+ `.import`)
- Delete: `game/look/atmosphere/textures/mist_puff_a.png` (+ `.import`)
- Delete: `game/look/atmosphere/textures/mist_puff_b.png` (+ `.import`)

**Interfaces:**
- Consumes: Task 1 textures (`billow_noise_soft.png`, `wisp_noise_a.png`, `smoke_curl_normal.png`), Task 2 `soft_mist.gdshader` (`use_gaussian_envelope`, `detail_tex`, `curl_tex`, `warp_strength`).
- Produces: Upgraded airy bursts in `DebrisVfx`, `LightningBolt`, and `SiphonVfx._dust_fx`; preserved `water_splash.png` silhouette on `SiphonVfx._splash_fx` (`use_gaussian_envelope = 0.0`); clean `game/look/atmosphere/textures/` with zero unreferenced old puff blobs.

- [ ] **Step 1: Upgrade `DebrisVfx`, `LightningBolt`, and `SiphonVfx`**

1. **`game/look/atmosphere/debris_vfx.gd`:** Replace `SMOKE_TEX` and `NOISE_TEX` with `BILLOW_TEX` (`billow_noise_soft.png`), `WISP_TEX_NOISE` (`wisp_noise_a.png`), and `CURL_TEX` (`smoke_curl_normal.png`). In `spawn_impact_burst()`, configure `smoke_mat` with `use_gaussian_envelope = 1.0`, `noise_tex = BILLOW_TEX`, `detail_tex = WISP_TEX_NOISE`, `curl_tex = CURL_TEX`, `warp_strength = 0.07`, `opacity = 0.44`, `erode_softness = 0.52`, `soft_fade_dist = 1.5` (removing `use_puff_rgb`). On `smoke_proc`, enable `turbulence_enabled = true` (`strength = 0.55`), add expanding `scale_curve` (`0.7 → 1.5 → 2.1`), and set `smoke.amount = 14`.
2. **`game/look/atmosphere/lightning_bolt.gd`:** Replace `MIST_TEX` and `NOISE_TEX` with `BILLOW_TEX`, `WISP_TEX`, `CURL_TEX`. Configure `_mist_mat` with `use_gaussian_envelope = 1.0`, `noise_tex = BILLOW_TEX`, `detail_tex = WISP_TEX`, `curl_tex = CURL_TEX`, `warp_strength = 0.07`, `erode_softness = 0.52`.
3. **`game/look/siphon_vfx.gd`:** Replace `SMOKE_TEX` and `NOISE_TEX` with `BILLOW_TEX`, `WISP_TEX`, `CURL_TEX`. Update `_make_particles(...)` to take `use_gaussian: bool` (or pass `use_gaussian_envelope = 1.0` for `_dust_fx` with `opacity = 0.36`, `erode_softness = 0.50`, `detail_tex = WISP_TEX`, `curl_tex = CURL_TEX`, and **`use_gaussian_envelope = 0.0`** for `_splash_fx` with `puff_tex = WATER_SPLASH_TEX` — Review Focus #1).

- [ ] **Step 2: Verify zero remaining references to old blob textures, then delete them**

Run: `rg -n "smoke_puff_a|smoke_puff_b|mist_puff_a|mist_puff_b" game/`
Expected: Zero matches.
Delete `game/look/atmosphere/textures/{smoke_puff_a,smoke_puff_b,mist_puff_a,mist_puff_b}.png` and their `.import` files.

- [ ] **Step 3: Verify headless import & scene load cleanly**

Run: `godot --headless --path . --import --quit && godot --headless --path . --quit`
Expected: Exit 0, zero missing-resource or shader errors.

- [ ] **Step 4: Commit**

```bash
git add game/look/atmosphere/debris_vfx.gd game/look/atmosphere/lightning_bolt.gd \
        game/look/siphon_vfx.gd game/look/atmosphere/textures/
git commit -m "feat(vfx): migrate debris, lightning, and siphon dust to BotW airy mist and retire old blob puffs"
```

---

### Task 7: Live Visual Verification & In-Engine Calibration

**Files:**
- Modify (only if visual inspection reveals tuning adjustments): `game/look/atmosphere/shaders/soft_mist.gdshader`, `game/look/atmosphere/poi_atmosphere.gd`, `game/look/atmosphere/local_weather_fx.gd`, `game/behaviours/geyser.gd`, `game/look/voxel_flames.gd`

**Interfaces:**
- Consumes: Tasks 1–6 and `tools/play/play.sh` live playtest runner.
- Produces: Visually verified screenshots across all smoke/mist scenarios and any final calibrated tuning commit.

- [ ] **Step 1: Run a live visual verification play script via `tools/play/play.sh`**

Create a temporary play script in scratch (or `/tmp/play_smoke_check.gd`, never committed; or a temporary script inside `tools/play/scripts/` deleted after the run) extending `PlayLib` that captures PNG screenshots via `await shot(...)` covering every Review Focus & spec scenario:
1. **Daytime POI skyline & Freighter boiler / Seawall cryo / Floating island halos** (checking continuous airy plumes, zero individual puff outlines, world-locked sun lighting — Review Focus #2).
2. **Burning voxels (`world.add_element_box` fire on wood near camera)** at Day and at Night (checking BotW campfire soot→cream plume, spatial thinning, wind drift, and natural night dimming — Review Focus #3 & #5).
3. **Triggered Steam Geyser (`Geyser.erupt`)** near camera (checking turbulent rising white steam column, zero sphere balls, smooth tail fade).
4. **Local Weather fronts** via `weather.tonight` + `clock`: `rain` (rain mist), `cold` (spindrift), `fog` (fog wisps), and `surge` (dark boiling steam distinct from white geyser).
5. **Siphon splash & dust** (or `white_room.tscn` quick load check for Review Focus #1 & #4).

Run: `tools/play/play.sh <script>` (and remove the temporary script afterward).
Expected: `PLAY DONE ... 0 failed`, zero engine/shader errors in `godot.log`.

- [ ] **Step 2: Visually inspect every captured PNG with `read_file` and calibrate**

Inspect all output PNGs in `tools/play/out/.../` using `read_file`:
- Verify ZERO individual circular puff edges, ZERO spinning-highlight artifacts, ZERO blotchy grey noise, ZERO sphere geysers, and crisp `SiphonVfx` water splashes.
- If any emitter looks too opaque, too faint, or still shows discrete silhouettes, adjust its `opacity`, `erode_softness`, `warp_strength`, `envelope_power`, `turbulence_noise_strength`, or `scale_curve` inline and re-shoot to confirm.

- [ ] **Step 3: Final verification & commit (if calibration edits were made)**

Run: `git status` (confirm no temporary play scripts, no `tests/` directory, and clean working tree) and `godot --headless --path . --quit`.
If any calibration tweaks were applied in Step 2, commit them:
```bash
git add game/look/ game/behaviours/geyser.gd
git commit -m "tune(atmosphere): calibrate BotW airy smoke and mist density, erosion, and night lighting"
```
