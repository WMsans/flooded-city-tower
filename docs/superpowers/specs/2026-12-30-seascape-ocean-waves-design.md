# Seascape Ocean Waves Design

## Intent & Why
The current ocean ([flood.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/world/flood.gd) + [flood_water.gdshader](file:///home/jeremy/Development/Godot/flooded-city-tower/game/look/atmosphere/flood_water.gdshader)) is a flat 2-triangle plane with fixed-speed normal-map ripples, so it reads as static. We want to replace it with rolling, choppy 3D waves modeled on Alexander Alekseev (TDM)'s "Seascape" Shadertoy—calmer during the day, turbulent at night and in storms—while keeping gameplay physics clean and predictable.

## Goals, Non-Goals & Constraints
- **Goals:**
  - Real 3D rolling wave silhouettes using TDM's `sea_octave()` heightfield (`ITER_GEOMETRY = 3` in vertex, `ITER_FRAGMENT = 5` distance-tapered in fragment).
  - Signature Seascape look: crisp Fresnel sky reflections, refracted deep water base, sunlit/moonlit wave-crest subsurface glow, and distance-adaptive specular glints.
  - Smooth progression from calm daytime swells to turbulent night swells (further amplified by stormy weather fronts and squalls), with zero phase jumps when wave speed changes.
  - Seamless integration with [atmosphere_director.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/look/atmosphere/atmosphere_director.gd) (day/night sky palette, weather fronts, lightning flashes, 3-band fog + HDR YFog + Mie scatter), `flood.harmful` night indigo tint, building shore fades, and [underwater.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/look/underwater.gd).
- **Non-Goals:**
  - **Visual-only waves:** Buoyancy, swimming, flotsam, sea ice, siphon aiming, and flood hazards continue using scalar `flood.level`. Wave amplitude stays bounded so floating rafts and slicks remain readable.
  - No FFT compute simulation, dynamic player wake ripples, or foam accumulation buffers.
- **Constraints:**
  - Must maintain frame-rate headroom (`DynamicResolution` targets 64 FPS) at all camera altitudes (sea level up to 250 m towers) and cover past the `3000 m` camera far plane (`8192×8192 m`).
  - No tests are allowed in this repository (per `AGENTS.md`).

## Approaches Considered
1. **Displaced CDLOD Quadtree Mesh + TDM Fragment Shading (Selected)**
   - Adapted from `JorisAR/GDWaterKart` (`QuadTree3D` + CDLOD vertex geomorphing): instead of hand-building polar ring index buffers, split the ocean with a camera-centered virtual quadtree of standard Godot `PlaneMesh` patches, frustum-culled and backed by a small `MeshInstance3D` pool.
   - **Trade-off:** Simple mesh setup (one shared `PlaneMesh`), real 3D wave silhouettes, mathematically crack-free LOD seams, low draw/vertex overhead, and native depth/shore/underwater integration.
2. **Flat Plane with Per-Pixel Raymarching (Rejected)**
   - Literal port of Seascape's 32-step `heightMapTracing()` in `fragment()`.
   - **Trade-off:** Pixel-perfect silhouettes, but heavy per-pixel ALU cost (~190+ noise/trig evaluations per water pixel) that would hurt frame rate and complicate building intersections and underwater dives.
3. **Flat Plane with Procedural Normals Only (Rejected)**
   - Swap normal map for TDM normals without vertex displacement.
   - **Trade-off:** Cheapest change, but waterline stays flat against buildings so night turbulence lacks physical heave.

## Design

### 1. Vertex Splitting: Pooled CDLOD Quadtree (`game/world/flood.gd`)
Inspired by `GDWaterKart`'s `QuadTree3D.gd` and CDLOD geomorphing, adapted for an infinite camera-following ocean without pre-instantiating thousands of tree nodes:
- **Single shared `PlaneMesh`:** `size = Vector2(1.0, 1.0)`, `subdivide_width = 47`, `subdivide_depth = 47` (`N = 48` cells, `49×49 = 2,401` vertices per patch; even cell count for CDLOD morphing).
- **Virtual quadtree traversal:** Root span `8192.0 m` (`lod 7`) down to `64.0 m` (`lod 0`, `~1.33 m` vertex spacing right around the player).
- **World-grid snapping:** The root center snaps to `SNAP = 256.0 m` in world XZ (a multiple of near/mid patch sizes and vertex spacings), and waves evaluate in world XZ *after* morphing so vertices stay locked in world space and never swim when moving.
- **Crack-free CDLOD ranges (`k = 2.5`, `morph_range = 0.20`):**
  - `ranges = [160, 320, 640, 1280, 2560, 5120, 10240, 20480]` (3D distance from camera to quad AABB, so climbing tall towers naturally steps down detail smoothly).
  - For each visible leaf patch at `lod L`: `min_lod_morph_distance = ranges[L] * 0.80`, `max_lod_morph_distance = ranges[L]`. Because `ranges[L] + sqrt(2) * S_L < ranges[L + 1] * 0.80`, every shared `L`/`L+1` boundary has `morph_factor == 1.0` on the fine side and `0.0` on the coarse side—zero T-junction cracks.
- **Frustum culling & pooling:** Each frame (or when camera moves/rotates), traverse the quadtree in GDScript, test each quad's padded AABB against `camera.get_frustum()`, and assign visible leaves (~25–50 patches) to a reusable pool of `MeshInstance3D` nodes sharing `flood.material`, setting `position`, `scale = Vector3(patch_size, 1, patch_size)`, `custom_aabb`, and the 3 instance uniforms (`patch_size`, `min_lod_morph_distance`, `max_lod_morph_distance`).

### 2. Seascape Shader (`game/look/atmosphere/flood_water.gdshader`)
- **CDLOD vertex morph (FP-safe):**
  - Compute integer grid index `vec2 idx = round(UV * vertex_resolution);` and `vec2 odd = mod(idx, 2.0);`, shifting odd vertices by `-odd * (patch_size / vertex_resolution) * morph_factor` in XZ before sampling wave height.
- **TDM Wave Math:**
  - Port `hash()`, `noise()`, `sea_octave()`, and `octave_m = mat2(1.6, 1.2, -1.2, 1.6)` into a small shared include or directly in `flood_water.gdshader`.
  - Use a CPU-accumulated `sea_time` uniform (`_sea_time += dt * sea_speed`) so transitioning speed from day to night is completely smooth with no phase jump.
  - **Vertex stage:** 3 octaves (`ITER_GEOMETRY = 3`) in world XZ, centered around `0.0` (subtracting mean octave height so `flood.level` stays the visual average waterline), with vertical displacement smoothly faded to `0` over `350..850 m` from the camera so the distant horizon stays clean.
  - **Fragment stage:** 5 octaves (`ITER_FRAGMENT = 5`) finite-difference normals with distance-adaptive epsilon (`max(0.06, dist * 0.0018)`) and smooth octave attenuation with distance to prevent far-field aliasing/sparkle.
- **Shading & Atmosphere Integration (our call, adjustable):**
  - Fresnel reflection sampling `sky_color` / `sky_horizon_color` (pushed by `AtmosphereDirector`, including overcast & lightning flashes), blended with optional SSR when `scene_color_ready`.
  - Refracted deep water base (`water_color`, respecting `flood.harmful` dark indigo at night) + TDM diffuse wrap + wave-crest subsurface glow (`sea_water_color * crest_factor * atten`), plus subtle crest foam highlight at high night/storm choppiness.
  - Directional sun/moon specular highlight in `light()` using TDM's distance-adaptive sharpness.
  - Existing depth-buffer shore fade against buildings and `atmo_eval_fog(wpos, CAMERA_POSITION_WORLD)` 3-band fog + HDR YFog + Mie scatter.
  - Clean underwater behavior with [underwater.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/look/underwater.gd) (shader swap works across all pooled patches; disable/flatten displacement cleanly while submerged).

### 3. Day vs. Night & Weather Wave Tuning (`atmosphere_director.gd`, `atmosphere_state.gd`, `weather_profile.gd`)
Drive four Seascape wave uniforms smoothly across `KEYS` and active weather fronts/squalls:
- **Day (Morning / Noon):** Calm, gently rolling ocean (`sea_height ≈ 0.25–0.32`, `sea_choppy ≈ 2.2`, `sea_speed ≈ 0.55`, `sea_freq ≈ 0.12`, luminous turquoise-green crest glow).
- **Dusk / Pre-Dawn:** Building swell (`sea_height ≈ 0.55–0.70`, `sea_choppy ≈ 3.4`, `sea_speed ≈ 0.85`).
- **Night (Early / Midnight):** Turbulent, choppy swells (`sea_height ≈ 0.90–1.05`, `sea_choppy ≈ 4.6`, `sea_speed ≈ 1.35`, `sea_freq ≈ 0.15`, moody deep blue-slate crest catch).
- **Weather & squall modulation:** `tempest` and `thunder` (especially during squalls) amplify `sea_height` (capped at `~1.35` so visual-only waves don't bury rafts/hazards), `sea_choppy` (up to `~5.2`), and `sea_speed` (up to `~1.8`); `heat` stays slightly calmer.

## Left to Implementation
- Exact visual tuning of wave frequencies, crest subsurface intensity, specular gain, and shore fade width against the cel-shaded voxel buildings and AgX tonemapper.
- Verifying `FloodUnderwater` shader swap emits no missing instance-uniform warnings on pooled patches (adding a tiny game-local underwater shader variant if needed).
