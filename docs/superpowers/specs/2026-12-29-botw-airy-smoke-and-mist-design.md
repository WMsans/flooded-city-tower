# BotW-Style Airy Smoke & Mist Optimization Design

**Date:** 2026-12-29
**Status:** Approved
**Parent Spec:** [2026-12-28-unified-atmosphere-weather-landmarks-design.md](2026-12-28-unified-atmosphere-weather-landmarks-design.md)

---

## 1. Intent & The Why

Right now, smoke and mist across the game read as **individual circular puffs** (and raw low-poly spheres on Steam Geysers) instead of the continuous, luminous, airy vapor seen in *The Legend of Zelda: Breath of the Wild*.

### Root Causes in the Current Build
1. **Hard-bounded single puff sprites & blotchy color:** Every pool in [poi_atmosphere.gd](../../../game/look/atmosphere/poi_atmosphere.gd), [local_weather_fx.gd](../../../game/look/atmosphere/local_weather_fx.gd), [debris_vfx.gd](../../../game/look/atmosphere/debris_vfx.gd), and [lightning_bolt.gd](../../../game/look/atmosphere/lightning_bolt.gd) repeats a single centered blob sprite (`smoke_puff_a/b.png`, `mist_puff_a/b.png`). Worse, `smoke_puff_a.png` bakes noisy dark greyscale contrast directly into color via `use_puff_rgb = 1.0`, visibly outlining every individual billboard.
2. **Sparse spacing & static noise:** `PoiAtmosphere` stretches 7–14 quads across 28–68 m plumes and places 6–12 quads around wide island/canyon rings, leaving open gaps between discs. [soft_mist.gdshader](../../../game/look/atmosphere/shaders/soft_mist.gdshader) multiplies alpha by a single scrolling noise without UV curl-warping.
3. **Spinning-light bug:** `soft_mist.gdshader` computes its top-lit gradient from `1.0 - UV.y` *after* rotating the billboard quad by `ang = v_phase * rotate_by_phase + TIME * spin_speed`, causing each puff's "lit top" to rotate upside-down and betray individual spinning quads.
4. **Raw sphere geysers & smokeless burning voxels:** [geyser.gd](../../../game/behaviours/geyser.gd) still emits 36 unshaded `SphereMesh` balls, and [voxel_flames.gd](../../../game/look/voxel_flames.gd) renders flames with no rising smoke plume to match the BotW campfire look or visually back [sight.gd](../../../game/behaviours/sight.gd)'s smoke-blocks-sight rule.

### Reference Ground Truth (Observed in BotW Wii U `GameResident.esetlist`)
Direct read-only inspection of the user's BotW Wii U install (`Bootup.pack/Effect/GameResident.sesetlist`, `EFTB` — `Chemical_Cooking`, `Test_ChemicalSmoke`, `Test_Chemical_Steam`, `Anti_Chemical_Steam`, `TerraWat_hot01`, `FieldHaze_Lv01`, `VolumeMaskFog01/02`, `DLC2_DgnScnVolcano_Far` — and `Bootup_Graphics.pack` `gsys.bptclconf` / `SHDB`) shows that BotW achieves its continuous airy feel with **one unified billboard pipeline (`Effect_Smoke` + `FCSF` curl-noise field)** rather than discrete puff silhouettes or heavy 3D meshes:
- **Invisible radial Gaussian brush (`CLAMP`):** Slot 0/envelope (`T18`, `T30`, `T61`, `T76`) is a pure, ultra-smooth radial falloff—zero bumpy circle outline baked into the mask.
- **Dual-scrolling seamless cloud + silky wisp layers (`REPEAT`):** Two seamless tiling soft textures (`T42` + `T23` in `Chemical_Cooking`, `T62` + `T63` in `FieldHaze`, `T16` + `T60` in `Volcano_Far`) scroll continuously *through* the invisible radial disc at independent UV scales and speeds so motion crosses quad boundaries seamlessly.
- **Low-contrast warm/atmospheric shading & low per-layer alpha:** `Chemical_Cooking` separates lit `(0.82, 0.84, 0.74)` and shadow `(0.68, 0.71, 0.61)` by only ~16% (peak alpha `0.56`); `FieldHaze_Lv01` drops to `0.10–0.16` alpha; `TerraWat_hot01` drops to `0.025–0.10`.
- **3D curl-noise turbulence (`FCSF`) + large lifetime expansion + generous depth soft-fade:** Almost every emitter attaches a curl-noise velocity field, expands strongly over a 2–4 s lifetime (`Test_ChemicalSmoke`: `1× → 8×`), uses generous depth soft-fade (`0.75 m` cooking pot up to `10–50 m` haze/volcano), and blends through unified 3-band fog.

*(Licensing boundary: zero Nintendo assets or textures are copied. Every texture in our implementation comes from the user's licensed `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` plus analytic shader math.)*

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **Rebuild [soft_mist.gdshader](../../../game/look/atmosphere/shaders/soft_mist.gdshader)** around BotW's `Effect_Smoke` pipeline: analytic radial Gaussian envelope, dual-scrolling seamless billow + wisp textures in **unrotated flow UV space**, curl normal-map UV warping, world-space directional sun + hemisphere soft-wrap lighting (`atmo_sun_dir`), smooth wide-band age erosion, depth soft-fade, and `atmo_apply_fog`.
- **Extract 4 lean seamless textures (`256×256`)** from `All In 1 Vfx Toolkit v2.1.unitypackage` into `game/look/atmosphere/textures/` and retire unreferenced round-blob puff textures once migrated.
- **Upgrade all existing smoke & mist emitters** to overlapping, curl-turbulent, low-contrast airy volumes:
  - All 6 major POI signatures in [poi_atmosphere.gd](../../../game/look/atmosphere/poi_atmosphere.gd)
  - All 4 local weather mist/steam emitters in [local_weather_fx.gd](../../../game/look/atmosphere/local_weather_fx.gd) (`rain_mist`, `spindrift`, `fog_wisps`, `surge_steam`)
  - Impact smoke/mist bursts in [debris_vfx.gd](../../../game/look/atmosphere/debris_vfx.gd) and [lightning_bolt.gd](../../../game/look/atmosphere/lightning_bolt.gd)
  - Siphon dust in [siphon_vfx.gd](../../../game/look/siphon_vfx.gd) (preserving crisp `water_splash.png` silhouettes on `_splash_fx`)
- **Upgrade [geyser.gd](../../../game/behaviours/geyser.gd)** from 36 raw `SphereMesh` balls to a turbulent rising BotW steam `GPUParticles3D` column.
- **Add a pooled burning-voxel smoke emitter** paired with [voxel_flames.gd](../../../game/look/voxel_flames.gd), delivering BotW's campfire soot-to-cream rising plume synced to wind and time-of-day lighting.

### Non-Goals
- No gameplay changes to `Geyser` physics/lift/wetting/lifetime (`LIFE = 2.5 s`), `Weather` mechanics, `Sight`/`Haze` line-of-sight logic, `VoxelFlames` burning-point sampling gameplay, or `AtmosphereEffect` post-cel air fog.
- No new ribbon shader/mesh system (`smoke_ribbon.gdshader`) and no 3D volumetric/raymarched smoke meshes.
- No automated tests (per `AGENTS.md`: **no tests are allowed in this repository**).

### Anti-Goals
- **No individual puff outlines or spinning highlights:** Adjacent overlapping quads must melt into continuous undulating air with light locked to world sun/sky direction.
- **No blotchy greyscale RGB multiply:** Retire `use_puff_rgb = 1.0` blotches from smoke/dust.
- **No M1 performance regression:** Keep `PoiAtmosphere` within its 3 batched `MultiMeshInstance3D` draw calls, cap burning-voxel smoke tightly (`amount = 144`, spatial thinning), and stay inside the `64 fps` `DynamicResolution` budget (`< 1.0 ms` total atmosphere GPU overhead).

---

## 3. Constraints

- **Reuse Existing Global Shader Uniforms (`project.godot`):** `AtmosphereState.push_shader_globals()` already pushes `atmo_sun_dir`, `atmo_hemi_sky`, `atmo_hemi_ground`, `atmo_fog_*`, `atmo_yfog_*`, `atmo_sun_scatter_color`, `atmo_mie_g`, and `atmo_cloud_shadow_params` (`.xy` = normalized wind XZ). **No new global shader parameters need to be registered in `project.godot`.**
- **`SiphonVfx` Backward Compatibility *(my call)*:** [siphon_vfx.gd](../../../game/look/siphon_vfx.gd) uses `soft_mist.gdshader` for both `_dust_fx` and `_splash_fx` (`water_splash.png`). Adding a `use_gaussian_envelope` uniform (default `1.0`) lets `_splash_fx` pass `0.0` to preserve its authored `puff_tex` water-splash cutout while all smoke/mist/dust callers use `1.0` (analytic Gaussian envelope).
- **Headless, `flat_room`, & `white_room` Safety:** Every new/upgraded `GPUParticles3D` (`Geyser`, `VoxelFlames` fire smoke) must guard `DisplayServer.get_name() == "headless"` and operate cleanly with sensible fallback defaults when `AtmosphereDirector` is absent (e.g., in [white_room.tscn](../../../game/debug/white_room.tscn)).
- **Clean Lifecycle on Restart:** `VoxelFlames` smoke particles live as a child of `$Flames` in [main.tscn](../../../game/main.tscn) and clear/free automatically with the run scene; `Geyser` particles free cleanly with the `Geyser` node at `LIFE = 2.5 s`.
- **Lean Texture Budget:** Extract only 4 seamless `256×256` PNG textures from `All In 1 Vfx Toolkit v2.1.unitypackage` (linear/grayscale/normal as appropriate). Remove `smoke_puff_a.png`, `smoke_puff_b.png`, `mist_puff_a.png`, and `mist_puff_b.png` (plus their `.import` files) once zero files reference them.

---

## 4. Approaches Considered

### Approach 1: Faithful BotW `Effect_Smoke` Pipeline Across All Smoke & Mist *(Selected)*
Rebuild [soft_mist.gdshader](../../../game/look/atmosphere/shaders/soft_mist.gdshader) around BotW's exact `Effect_Smoke` architecture (analytic radial Gaussian envelope, dual-scrolling seamless billow + wisp textures, curl UV warp, world-space directional lighting, wide smooth age erosion) and apply it with 3D curl turbulence, larger overlapping expansion, and low-contrast palettes across `PoiAtmosphere`, `LocalWeatherFx`, `Geyser`, `VoxelFlames` fire smoke, `DebrisVfx`, `LightningBolt`, and `SiphonVfx` dust.
- *Trade-off:* One clean, unified shader and pipeline across the entire project matching BotW's own implementation 1:1; tall POI plumes use ~2× more overlapping low-alpha instances (still batched into the 3 existing `MultiMeshInstance3D` draw calls).

### Approach 2: BotW `Effect_Smoke` + Dedicated Flowing Ribbons for Tall Columns Only
Same upgraded `soft_mist.gdshader` for mist, weather, halos, bursts, and burning-voxel smoke, plus a second camera-facing ribbon shader (`smoke_ribbon.gdshader` using `SmokeTrail8/9/15`) exclusively for POI boiler/ember columns and `Geyser`.
- *Trade-off:* Slightly lower overdraw on 65 m boiler plumes and guaranteed continuous silhouette on fast 14 m geysers, at the cost of maintaining a second shader + procedural ribbon meshes whose motion differs slightly from BotW's unified curl-drifting particles.

*(True 3D volumetric/raymarched meshes were ruled out early: too expensive for M1's `< 1.0 ms` budget and prone to stiff geometric silhouettes compared to BotW's painterly 2D-in-3D approach.)*

**Why Approach 1:** Direct inspection of BotW's `GameResident.esetlist` confirmed BotW uses one unified Gaussian-envelope + dual-scrolling-noise + curl-turbulence billboard recipe for everything from a cooking pot to Death Mountain. Adopting it directly gives maximum visual cohesion with minimal shader complexity.

---

## 5. Detailed Design

### 5.1 Curated Textures (`game/look/atmosphere/textures/`)

Reuse existing seamless `cloud_noise_a.png` and `cloud_noise_b.png`, and extract 4 new seamless `256×256` textures from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage`:

| Output File | Source in Unity Pack | Role (BotW Equivalent) |
|---|---|---|
| `billow_noise_soft.png` | `Textures/Noise/Noise40.png` | Ultra-smooth low-frequency cloud billow (BotW `T42` / `T62`) |
| `wisp_noise_a.png` | `Textures/Noise/Noise10.png` | Silky swirling fluid wisps (BotW `T23`) |
| `wisp_noise_b.png` | `Textures/Noise/Noise60.png` | Soft vertically stretched rising vapor streaks for plumes/steam/geysers |
| `smoke_curl_normal.png` | `Textures/Distortion Normal Maps/DistortionNoise1.png` | Seamless swirling curl normal map for gentle UV flow distortion |

Once all scripts migrate off `smoke_puff_a.png`, `smoke_puff_b.png`, `mist_puff_a.png`, and `mist_puff_b.png`, remove those 4 files and their `.import` metadata.

---

### 5.2 Rebuilt `soft_mist.gdshader` (`game/look/atmosphere/shaders/soft_mist.gdshader`)

Preserves both `MultiMeshInstance3D` (`use_instance_custom = 1.0`, `INSTANCE_CUSTOM = vec4(phase, erosion, tint_mix, alpha_mul)`) and `GPUParticles3D` (`use_instance_custom = 0.0`, `INSTANCE_CUSTOM.xy = (phase, normalized_age)`, `COLOR = fade & color ramp`) conventions.

#### New / Updated Uniforms
- **Envelope:** `use_gaussian_envelope = 1.0`, `envelope_power = 2.4` (Gaussian falloff steepness), `puff_tex` (retained for `use_gaussian_envelope <= 0.5`).
- **Dual-Scrolling Seamless Layers + Curl Warp:**
  - `noise_tex` (`repeat_enable`), `noise_scale = 1.05`, `scroll_speed = vec2(0.03, -0.09)`, `noise_influence = 0.72`
  - `detail_tex` (`repeat_enable`), `detail_scale = 0.70`, `detail_scroll = vec2(-0.02, -0.055)`, `detail_influence = 0.55`
  - `curl_tex` (`repeat_enable`), `curl_scale = 0.85`, `curl_scroll = vec2(0.015, -0.04)`, `warp_strength = 0.065`
- **Erosion:** `erode_amount = 0.04`, `erode_strength = 0.42`, `erode_softness = 0.52` (wide soft band prevents hard cutout edges).
- **World-Space Lighting:** `base_color`, `lit_color`, `rim_color`, `rim_strength = 0.20`, `sun_lit_weight = 0.60` (blend between `atmo_sun_dir` wrap and world-up sky light), `backscatter_strength = 0.22`, `opacity`, `emissive_gain = 1.0`. (`use_puff_rgb` retired / removed from active shading so blotchy RGB never outlines quads.)

#### Vertex & Fragment Math
1. **Unrotated Flow & Lighting Coordinates *(fixes the spinning-light bug)*:**
   - In `vertex()`, compute camera basis (`cam_right`, `cam_up`, `cam_fwd`) and rotated quad basis (`r`, `u` by `ang = v_phase * rotate_by_phase + TIME * spin_speed`).
   - Pass **unrotated** quad coordinates `v_unrot_uv` (`0.5 + (r_local_xy)` rotated back into camera screen space) so both **scrolling noise flow** and **pseudo-3D puff normal** stay locked to world/screen orientation instead of spinning upside-down with each quad!
   - Also compute `v_sun_local` (projection of `normalize(atmo_sun_dir)` onto `(cam_right, cam_up, cam_fwd)`) and `v_up_local` (projection of `vec3(0, 1, 0)` onto `(cam_right, cam_up, cam_fwd)`) once per vertex.
2. **Envelope:**
   - `vec2 p = UV * 2.0 - 1.0; float r2 = dot(p, p);`
   - When `use_gaussian_envelope > 0.5`: `float env = exp(-r2 * envelope_power) * smoothstep(1.0, 0.18, sqrt(r2));` (strictly `0.0` at quad edge, smooth bell core, zero circular seam).
   - Otherwise: `float env = texture(puff_tex, UV).a;`
3. **Curl-Warped Dual-Scrolling Noise:**
   - `vec2 curl_uv = v_unrot_uv * curl_scale + curl_scroll * TIME + vec2(v_phase * 0.29, v_phase * 0.53);`
   - `vec2 warp = (texture(curl_tex, curl_uv).rg * 2.0 - 1.0) * warp_strength * mix(0.65, 1.35, v_erosion);`
   - `float n1 = texture(noise_tex, v_unrot_uv * noise_scale + scroll_speed * TIME + vec2(v_phase * 0.37, v_phase * 0.61) + warp).r;`
   - `float n2 = texture(detail_tex, v_unrot_uv * detail_scale + detail_scroll * TIME + vec2(v_phase * 0.71, v_phase * 0.23) - warp * 0.55).r;`
   - `float cloud = mix(1.0, n1, clamp(noise_influence, 0.0, 1.0)) * mix(1.0, n2, clamp(detail_influence, 0.0, 1.0));`
   - `float erode = clamp(erode_amount + v_erosion * erode_strength, 0.0, 0.94);`
   - `float mask = smoothstep(erode, erode + max(erode_softness, 0.10), env * cloud);`
4. **Soft Depth / Near / Waterline Fades & Shelter Clip:** Retain existing reverse-Z depth soft-fade, `near_fade`, `water_fade`, and `roof_height_tex` shelter clip.
5. **World-Space Soft-Wrap Lighting + Atmospheric Fog:**
   - Construct soft dome normal in camera space from unrotated offsets `vec2 b = v_unrot_uv * 2.0 - 1.0` perturbed subtly by `(n1 - n2) * 0.22`: `vec3 n_cam = normalize(vec3(b.x, -b.y, 0.82) + vec3((n1 - 0.5) * 0.25, (n2 - 0.5) * 0.25, 0.0));`
   - `float sun_wrap = clamp(dot(n_cam, v_sun_local) * 0.5 + 0.5, 0.0, 1.0);`
   - `float sky_wrap = clamp(dot(n_cam, v_up_local) * 0.5 + 0.5, 0.0, 1.0);`
   - `float lit_k = clamp(mix(sky_wrap, sun_wrap, clamp(sun_lit_weight, 0.0, 1.0)) * 0.78 + v_tint_mix * 0.22, 0.0, 1.0);`
   - `vec3 col = mix(base_color, lit_color, smoothstep(0.08, 0.92, lit_k));` (matching BotW's `0.04..0.92` soft ramp!)
   - Forward sun backscatter + gentle backlit edge rim: `float cos_sun = clamp(dot(normalize(v_world_pos - CAMERA_POSITION_WORLD), normalize(atmo_sun_dir)), 0.0, 1.0);` `col += rim_color * (rim_strength * (1.0 - mask * 0.7) * (0.35 + 0.65 * lit_k) + backscatter_strength * pow(cos_sun, 3.0) * (1.0 - mask * 0.45));`
   - Multiply by `COLOR.rgb * max(emissive_gain, 0.0)` and apply `atmo_apply_fog(col, v_world_pos, CAMERA_POSITION_WORLD)`.

---

### 5.3 POI Atmosphere (`game/look/atmosphere/poi_atmosphere.gd`)

Keeps the exact 3 batched `MultiMeshInstance3D` pools (`PoiSootSmoke`, `PoiPaleMist`, `PoiStormCollar`), visibility ranges, and `0.5 s` flood-submergence rules, upgrading them to BotW overlap, analytic curl drift, and low-contrast airy blending:

- **Analytic 3D Curl-Like Drift Helper *(my call)*:** Replace single-frequency lateral `sin()` sway with a cheap two-octave phase-offset 3D curl-like displacement along `(wind_perp, UP, wind_xz)` so rising plumes and mist halos undulate like BotW's `FCSF` field without per-frame CPU noise lookups.
- **Pool Textures & Calibrated Overlap/Alpha Targets:**

| POI Archetype | Pool | Puffs (Old → New) | Scale Range | Peak Per-Puff Alpha | Soft Depth Fade | Primary / Detail Noise | Palette / Notes |
|---|---|---|---|---|---|---|---|
| **Freighter Boilers** | `PoiSootSmoke` | `14 → 32` | `5.0 → 26.0 m` | `0.42` | `6.0 m` | `billow_noise_soft` + `wisp_noise_b` | Low-contrast dark charcoal `(0.18, 0.19, 0.22)` → warm sunlit taupe `(0.48, 0.46, 0.44)`, warm ember glow at mouth (`t < 0.22`) |
| **Sunken Island Embers** | `PoiSootSmoke` | `7 → 18` | `2.2 → 9.5 m` | `0.34` | `6.0 m` | `billow_noise_soft` + `wisp_noise_b` | BotW campfire ramp: warm dark soot at base → creamy beige `(0.82, 0.84, 0.74)` rising & dissolving |
| **Seawall Cryo Cascade** | `PoiPaleMist` | `18 → 34` | `11.0 → 24.0 m` | `0.34` | `7.5 m` | `billow_noise_soft` + `wisp_noise_a` | Downward-scrolling frosty mist (`scroll_speed.y > 0` or gentle drift), pale glacial blue-white |
| **Floating Island Halos** | `PoiPaleMist` | `12 → 24` | `18.0 → 34.0 m` | `0.26` | `7.5 m` | `billow_noise_soft` + `wisp_noise_a` | Wide sunlit cloud cushion with downwind wispy tails |
| **Sunken Island Surf** | `PoiPaleMist` | `6 → 14` | `8.0 → 16.0 m` | `0.22` | `7.5 m` | `billow_noise_soft` + `wisp_noise_a` | Continuous low coastal surf mist hugging waterline |
| **Skyline Ruin Canyons** | `PoiPaleMist` | `8 → 16` | `18.0 → 34.0 m` | `0.20` | `7.5 m` | `billow_noise_soft` + `wisp_noise_a` | Broad diffuse mid-canyon haze layers |
| **Beacon Spire Crown** | `PoiStormCollar` | `16 → 28` | `28.0 → 46.0 m` | `0.36` | `10.0 m` | `cloud_noise_a` + `wisp_noise_a` | Brooding dark-indigo storm collar churning smoothly around spire crown |

*(Note: `PoiSootSmoke` pool material `opacity` = `0.62`, `PoiPaleMist` = `0.48`, `PoiStormCollar` = `0.54`, all with `erode_softness = 0.54–0.62` and `warp_strength = 0.06–0.08`; per-anchor `alpha` above multiplies `INSTANCE_CUSTOM.w`.)*

---

### 5.4 Local Weather Mist & Steam (`game/look/atmosphere/local_weather_fx.gd`)

Upgrade all 4 mist/steam `GPUParticles3D` layers (`_rain_mist`, `_spindrift`, `_fog_wisps`, `_surge_steam`):
- Switch all 4 materials to `use_gaussian_envelope = 1.0`, dual-scrolling seamless noise (`billow_noise_soft` + `wisp_noise_a`/`b`), `smoke_curl_normal` UV warp, `erode_softness = 0.56`, and wider `soft_fade_dist` (`2.6–4.5 m`).
- Enable **`turbulence_enabled = true`** (Godot's 3D curl-noise field, matching BotW `FCSF`) and add a smooth expanding **`scale_curve`** (`0.65 → 1.45` over lifetime) on all 4 `ParticleProcessMaterial`s.
- Increase overlap scales and lower per-particle opacity to BotW `FieldHaze` / `TerraWat_hot01` ranges:
  - `_rain_mist`: `amount = 56`, scales `6.5–11.5 m`, max opacity `0.13`, low-contrast luminous grey-blue.
  - `_spindrift`: `amount = 88`, scales `5.0–9.5 m`, max opacity `0.22`, fast wind-sheared crisp white-blue mist.
  - `_fog_wisps`: `amount = 38`, scales `14.0–24.0 m`, max opacity `0.12`, wide near-fade (`2.0–6.5 m`) so wisps glide effortlessly around the player.
  - `_surge_steam`: `amount = 84`, scales `5.5–10.5 m`, max opacity `0.38`, brooding dark charcoal-crimson with warm ember rim (unmistakably hazardous vs. white safe geysers).

---

### 5.5 Steam Geysers (`game/behaviours/geyser.gd`)

Replace `_build_column_particles()`'s `CPUParticles3D` + 36 `SphereMesh` balls (guarded for `DisplayServer.get_name() == "headless"`):
- Build a single `GPUParticles3D` child using `soft_mist.gdshader` (`use_gaussian_envelope = 1.0`, `billow_noise_soft` + `wisp_noise_b` fast upward scroll + `smoke_curl_normal` warp, `erode_softness = 0.52`, `soft_fade_dist = 1.8`, `near_fade_start = 0.5`, `near_fade_end = 1.8`):
  - `amount = 48`, `lifetime = 1.25 s`, `local_coords = false`, `emission_shape = EMISSION_SHAPE_CYLINDER` (or `BOX` `Vector3(RADIUS * 0.42, 0.3, RADIUS * 0.42)`), upward velocity `HEIGHT / 1.35 .. HEIGHT / 0.95` (`~10.4–14.7 m/s`), `turbulence_enabled = true` (`turbulence_noise_strength = 0.75`), expanding `scale_curve` (`1.4 → 3.6`, base `scale_min = 1.2, scale_max = 1.8`), clean luminous steam palette (`base_color = Color(0.76, 0.84, 0.90)`, `lit_color = Color(0.96, 0.98, 1.0)`), `opacity = 0.34`, `flood_y` set from `city.flood.level` if available.
  - Stop `emitting = false` once `_age >= LIFE - 0.55` so the column dissipates organically at the end of its `2.5 s` active window without altering gameplay physics.

---

### 5.6 Pooled Burning-Voxel Fire Smoke (`game/look/voxel_flames.gd` + `game/main.tscn`)

Bring the BotW campfire/cooking-pot smoke column directly to player-lit and world burning voxels:
- Add `@export var atmosphere: AtmosphereDirector` to [voxel_flames.gd](../../../game/look/voxel_flames.gd) and wire `atmosphere = NodePath("../Atmosphere")` on `$Flames` in [main.tscn](../../../game/main.tscn) (gracefully falling back to calm daylight defaults when `atmosphere == null`, e.g. in standalone test scenes).
- When not headless, `VoxelFlames._ready()` creates one pooled child `GPUParticles3D` (`FireSmoke`, `emitting = false`, manual world-space `emit_particle()` just like `VoxelFlames`, `local_coords = false`, `amount = 144`, `lifetime = 2.8 s`):
  - **Material:** `soft_mist.gdshader` (`use_gaussian_envelope = 1.0`, `billow_noise_soft` + `wisp_noise_a` + `smoke_curl_normal`, `scroll_speed = Vector2(0.02, -0.11)`, `detail_scroll = Vector2(-0.015, -0.07)`, `warp_strength = 0.075`, `erode_amount = 0.04`, `erode_strength = 0.46`, `erode_softness = 0.56`, `opacity = 0.38`, `soft_fade_dist = 1.2`, `near_fade_start = 0.6`, `near_fade_end = 2.0`).
  - **Process Material:** `turbulence_enabled = true` (`turbulence_noise_strength = 0.65`, `turbulence_noise_scale = 2.2`, `turbulence_influence_min = 0.2`, `turbulence_influence_max = 0.55`), `gravity = Vector3(0.0, 0.35, 0.0)`, `damping_min = 0.35`, `damping_max = 0.7`, `scale_min = 0.9`, `scale_max = 1.35`, expanding `scale_curve` (`0.75 → 3.1` over lifetime).
  - **BotW Soot-to-Cream Color Ramp (`color_ramp`):**
    - `0.00`: `Color(0.32, 0.25, 0.20, 0.0)` (invisible spawn above flames)
    - `0.12`: `Color(0.56, 0.51, 0.45, 0.88)` (warm dark soot right above fire)
    - `0.42`: `Color(0.84, 0.85, 0.76, 0.65)` (BotW luminous creamy-beige rising body)
    - `0.78`: `Color(0.82, 0.84, 0.78, 0.28)` (airy dissolving top)
    - `1.00`: `Color(0.80, 0.82, 0.78, 0.0)`
  - **Spatial Thinning & Wind/Lighting Sync *(my call — prevents overdraw spikes on large fires)*:**
    - On a `0.22 s` smoke tick (reusing the same `world.get_burning_points(box, MAX_POINTS)` result already fetched by `_process`—zero extra voxel queries!), deduplicate burning points into `1.2 m` world-grid cells (`Vector3i(floor(p / 1.2))`) and emit at most `12` smoke particles per tick (`p + Vector3(0, 0.5, 0)` so flames stay clear below).
    - Push initial velocity `Vector3(0, randf_range(1.6, 2.5), 0) + wind_xz * clampf(wind_speed * 0.22, 0.0, 3.8)` plus small random horizontal jitter, and update `FireSmoke`'s `visibility_aabb`, `flood_y`, and `base_color` / `lit_color` / `rim_color` from `atmosphere.state` (so fire smoke dims smoothly into cool moonlit tones at night while keeping a subtle warm underglow).

---

### 5.7 Impact Bursts & Siphon Dust (`debris_vfx.gd`, `lightning_bolt.gd`, `siphon_vfx.gd`)

- **[debris_vfx.gd](../../../game/look/atmosphere/debris_vfx.gd):** Migrate `SmokePuffs` to `use_gaussian_envelope = 1.0`, `billow_noise_soft` + `wisp_noise_a` + `smoke_curl_normal`, remove `use_puff_rgb = 1.0`, add `turbulence_enabled = true` + expanding `scale_curve` (`0.7 → 2.1`), `amount = 14`, `opacity = 0.44`, `erode_softness = 0.52`, `soft_fade_dist = 1.5`.
- **[lightning_bolt.gd](../../../game/look/atmosphere/lightning_bolt.gd):** Migrate `ImpactMist` to `use_gaussian_envelope = 1.0`, `billow_noise_soft` + `wisp_noise_a` + `smoke_curl_normal`, `erode_softness = 0.52`.
- **[siphon_vfx.gd](../../../game/look/siphon_vfx.gd):** Migrate `_dust_fx` to `use_gaussian_envelope = 1.0`, `billow_noise_soft` + `wisp_noise_a` + `smoke_curl_normal`, `erode_softness = 0.50`, `opacity = 0.36`; explicitly set `use_gaussian_envelope = 0.0` on `_splash_fx` so `water_splash.png` keeps its crisp water-splash shape.

---

## 6. What's Left to the Builder

- **Asset Extraction & Cleanup:** Extract the 4 textures (`Noise40.png` → `billow_noise_soft.png`, `Noise10.png` → `wisp_noise_a.png`, `Noise60.png` → `wisp_noise_b.png`, `DistortionNoise1.png` → `smoke_curl_normal.png`) from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage`, downscale to `256×256` PNG, verify seamless tiling, and delete unreferenced old blob textures (`smoke_puff_a/b.png`, `mist_puff_a/b.png` + `.import` files) once all callers are updated.
- **In-Engine Visual Calibration:** Capture and inspect live screenshots (via `tools/play/play.sh` or `Creative` mode) across Morning/Noon/Dusk/Night, Calm/Rain/Cold/Fog/Surge, all 6 POI archetypes, a triggered Steam Geyser, and burning voxels—fine-tuning `opacity`, `erode_softness`, `warp_strength`, `envelope_power`, `turbulence_noise_strength`, and `scale_curve` until individual puff boundaries are invisible and silhouettes stay readable across all lighting states.
