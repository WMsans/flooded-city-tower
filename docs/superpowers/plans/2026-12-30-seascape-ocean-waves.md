# Seascape Ocean Waves Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the static flat ocean plane with a pooled CDLOD quadtree ocean mesh (`GDWaterKart`-style) running TDM's "Seascape" multi-octave wave displacement and shading, smoothly shifting from calm daytime swells to turbulent night and storm waves.

**Architecture:** `Flood` ([game/world/flood.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/world/flood.gd)) replaces its single 2-triangle `PlaneMesh` with a camera-centered virtual CDLOD quadtree backed by a reusable pool of `MeshInstance3D` nodes sharing two unit `PlaneMesh` resources (`48×48` full patch and `24×24` partial quadrant, eliminating 2-level LOD jumps and T-junction cracks), snapped to a `256 m` world grid and frustum-culled each frame, while accumulating a continuous `sea_time` phase clock. [flood_water.gdshader](file:///home/jeremy/Development/Godot/flooded-city-tower/game/look/atmosphere/flood_water.gdshader) applies FP-safe CDLOD vertex geomorphing, 3-octave TDM `sea_octave()` vertex displacement (distance-faded near the horizon), distance-tapered 5-octave fragment normals, Seascape Fresnel reflections, crest subsurface glow, subtle stormy whitecaps, directional specular glints, shore depth fade, and existing 3-band atmospheric fog; a thin [flood_water_under.gdshader](file:///home/jeremy/Development/Godot/flooded-city-tower/game/look/atmosphere/flood_water_under.gdshader) keeps underwater dives clean across pooled patches. [atmosphere_director.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/look/atmosphere/atmosphere_director.gd) drives calm-day to turbulent-night Seascape uniforms across `KEYS`, active weather fronts, and squalls.

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, Godot Spatial Shader (GLSL), `AtmosphereDirector` / `WeatherProfile` / `atmo_eval_fog`.

**Spec:** [docs/superpowers/specs/2026-12-30-seascape-ocean-waves-design.md](../specs/2026-12-30-seascape-ocean-waves-design.md)

## Global Constraints

- **No tests allowed (`AGENTS.md`):** Do not create, restore, or run tests, and do not add a `tests/` directory. Verify each task with Godot headless parse/import/script check (`godot --headless --path . --editor --quit` — zero `SCRIPT ERROR` or `ERROR:` lines) plus targeted contract inspection.
- **Visual-only waves:** Do not alter physics/gameplay water queries (`flood.level`, `flood.depth_at(p)`, `Buoyancy`, `FloodHazards`, `Flotsam`, `SeaIce`, `Player` swimming). Clamp peak wave height (`<= 1.35 m`) so floating rafts and slicks remain readable during stormy nights.
- **Do not modify `addons/dk_voxel/`:** Keep all new or updated shaders and scripts under `game/`.
- **Preserve `Flood` public API & underwater dive:** Keep `level`, `harmful`, `material`, `set_base_water_color(c)`, `rise_to(y, seconds)`, `depth_at(p)`, and `FloodUnderwater`'s dive transition + `VoxelUnderwaterEffect` normal texture intact.
- **Horizon & frame-rate budget:** Cover `8192×8192 m` (past camera `far = 3000 m`), frustum-cull quads, and taper vertex displacement and high-frequency normal octaves with distance to prevent aliasing and respect `DynamicResolution` (64 FPS target).

## Review Focus

1. **LOD seams, T-junction cracks, and 2-level jumps across altitudes:** At both sea level (`y ≈ 2 m`) and tower tops (`y ≈ 220 m`), the quadtree must never place a `lod L` patch next to `lod L+2`, and shared `L`/`L+1` edges must have `morph_factor == 1.0` on the fine side and `0.0` on the coarse side (`RANGES = [160, 320, 640, 1280, 2560, 5120, 10240, 20480]`, `MORPH_RANGE = 0.20`, partial quadrant fallback `_half_mesh` with `24×24` cells) (owned by Tasks 1 & 2).
2. **Vertex swimming when moving across `SNAP` boundaries:** Shifting `Flood`'s snapped root center by `256 m` must keep near/mid vertices locked to the exact same world XZ grid (`256` is an exact multiple of `lod 0..4` patch sizes and spacings) and evaluate `sea_octave()` strictly on post-morph world XZ (owned by Tasks 1 & 2).
3. **Phase jumps when wave speed ramps between Day, Dusk, Night, and Squalls:** Multiplying `TIME * sea_speed` causes backward/jumpy waves whenever speed changes; `Flood` must accumulate `sea_time += dt * _sea_speed` monotonically on CPU and pass `sea_time` as a uniform (owned by Tasks 1 & 3).
4. **Underwater dive & `VoxelUnderwaterEffect` breakage:** `FloodUnderwater._process()` reads `water_normal_tex` from `flood.material` and swaps `flood.material.shader`; all pooled `MeshInstance3D` nodes must share `flood.material` as `material_override`, `flood_water_under.gdshader` must declare the CDLOD instance uniforms cleanly with `unshaded` rendering, and `underwater.gd` must swap cleanly without missing-uniform errors or null `normal_tex` (owned by Tasks 1 & 2).
5. **Horizon sparkle / grazing reflection blackouts / night `harmful` readability:** Far octaves (`i >= 2`) must taper smoothly with distance, grazing wave normals whose reflection dips below the horizon must be gently clamped toward up, and night `harmful` water must preserve its dark indigo tell (`HARMFUL_COLOR`) while still showing turbulent crest silhouettes and moonlit specular (owned by Tasks 2 & 3).

---

### Task 1: Pooled CDLOD Ocean Quadtree & Wave Clock in `Flood`

**Files:**
- Modify: `game/world/flood.gd`

**Interfaces:**
- Consumes:
  - `VoxelWorld.flood_height` (existing export `world: VoxelWorld`)
  - `Camera3D.global_position` and `Camera3D.get_frustum()`
  - Shader uniforms on `flood.material`: `water_color`, `sea_time`, `sea_height`, `sea_choppy`, `sea_freq`, `sea_water_color`, `sea_foam`
  - Per-instance uniforms on pooled `MeshInstance3D` nodes: `patch_size` (`float`), `patch_grid_res` (`float`), `min_lod_morph_distance` (`float`), `max_lod_morph_distance` (`float`)
- Produces:
  - Preserved API: `level: float`, `harmful: bool`, `material: ShaderMaterial`, `set_base_water_color(c: Color) -> void`, `rise_to(y: float, seconds: float) -> void`, `depth_at(p: Vector3) -> float`
  - New API: `set_wave_state(height: float, choppy: float, speed: float, freq: float, crest_color: Color, foam_amount: float) -> void`
  - Read-only wave clock: `sea_time: float`

- [ ] **Step 1: Replace single-plane setup in `game/world/flood.gd` with pooled CDLOD quadtree and wave clock**

Update `game/world/flood.gd` with:
- Constants:
  - `ROOT_SIZE := 8192.0`
  - `SNAP := 256.0`
  - `VERTEX_RES := 48` (even; full patch mesh `48×48` cells -> `subdivide = 47`, half quadrant mesh `24×24` cells -> `subdivide = 23`)
  - `MAX_LOD := 7` (`lod 0` size = `64.0 m`, ..., `lod 7` size = `8192.0 m`)
  - `MORPH_RANGE := 0.20`
  - `RANGES: Array[float] = [160.0, 320.0, 640.0, 1280.0, 2560.0, 5120.0, 10240.0, 20480.0]`
  - `AABB_HALF_Y := 4.0`
- Fields:
  - `var sea_time := 0.0`
  - Wave parameter backing fields with calm daytime defaults: `_sea_height := 0.28`, `_sea_choppy := 2.2`, `_sea_speed := 0.52`, `_sea_freq := 0.12`, `_sea_water_color := Color(0.32, 0.62, 0.48)`, `_sea_foam := 0.05`
  - `_full_mesh: PlaneMesh` (`size = Vector2.ONE`, `subdivide_width = VERTEX_RES - 1`, `subdivide_depth = VERTEX_RES - 1`)
  - `_half_mesh: PlaneMesh` (`size = Vector2.ONE`, `subdivide_width = (VERTEX_RES / 2) - 1`, `subdivide_depth = (VERTEX_RES / 2) - 1`)
  - `_pool: Array[MeshInstance3D] = []` and `_active_count := 0`
- Methods:
  - `_ready()`: duplicate `material`, build `_full_mesh` and `_half_mesh` (material left null on mesh; assigned as `material_override` on each pooled `MeshInstance3D` so `FloodUnderwater` shader swaps apply uniformly), initialize `level`, `_apply_color()`, `_apply_wave_params()`, and emit one fallback root patch if no camera is active yet (e.g. headless/editor preview).
  - `set_wave_state(height: float, choppy: float, speed: float, freq: float, crest_color: Color, foam_amount: float) -> void`: store values and push uniforms (`sea_height`, `sea_choppy`, `sea_freq`, `sea_water_color`, `sea_foam`) to `material`.
  - `_process(dt: float)`:
    1. Advance `sea_time += maxf(dt, 0.0) * _sea_speed` and push `material.set_shader_parameter(&"sea_time", sea_time)`.
    2. Fetch `cam := get_viewport().get_camera_3d()`. If `cam == null`, keep fallback single root patch visible and return.
    3. Snap `position.x = snappedf(cam.global_position.x, SNAP)` and `position.z = snappedf(cam.global_position.z, SNAP)`.
    4. Reset `_active_count = 0`, fetch `frustum := cam.get_frustum()`, and run `_select_lod(position.x, position.z, ROOT_SIZE, MAX_LOD, cam.global_position, frustum)`.
    5. Hide any remaining pooled nodes from `_active_count` to `_pool.size() - 1`.
  - Strugar CDLOD traversal algorithm (`_select_lod`):
    - Compute world `aabb` centered at `(cx, level, cz)` with size `(size, AABB_HALF_Y * 2.0, size)`.
    - If `not _aabb_in_frustum(aabb, frustum)`: return.
    - If `lod == 0` or `not _within_sphere(cam_pos, aabb, RANGES[lod - 1])`: `_emit_patch(cx, cz, size, lod, false)` and return.
    - Otherwise iterate the 4 child quadrants `q` of `half_size = size * 0.5` at `(cx ± size * 0.25, cz ± size * 0.25)`:
      - Compute child world `q_aabb`. If `not _aabb_in_frustum(q_aabb, frustum)`: continue.
      - If `_within_sphere(cam_pos, q_aabb, RANGES[lod - 1])`: recurse `_select_lod(qx, qz, half_size, lod - 1, cam_pos, frustum)`.
      - Else: `_emit_patch(qx, qz, half_size, lod, true)` (partial quadrant using `_half_mesh` with `patch_grid_res = float(VERTEX_RES / 2)` and parent `lod`'s morph range, preserving exact cell size `size / VERTEX_RES` and even/odd vertex parity).
  - `_emit_patch(cx: float, cz: float, size: float, lod: int, is_half: bool)`:
    - Acquire or create `MeshInstance3D` in `_pool[_active_count]` (`cast_shadow = SHADOW_CASTING_SETTING_OFF`, `material_override = material`).
    - Set `mesh = _half_mesh if is_half else _full_mesh`, `position = Vector3(cx - position.x, 0.0, cz - position.z)`, `scale = Vector3(size, 1.0, size)`, `custom_aabb = AABB(Vector3(-0.5, -AABB_HALF_Y, -0.5), Vector3(1.0, AABB_HALF_Y * 2.0, 1.0))` (local space, before scale), `visible = true`.
    - Set instance shader parameters:
      - `patch_size = size`
      - `patch_grid_res = float(VERTEX_RES / 2 if is_half else VERTEX_RES)`
      - `min_lod_morph_distance = RANGES[lod] * (1.0 - MORPH_RANGE)`
      - `max_lod_morph_distance = RANGES[lod]`
    - Increment `_active_count`.
  - `_aabb_in_frustum(aabb: AABB, frustum: Array[Plane]) -> bool`: for each plane in `frustum`, test the positive corner `p` (choosing `aabb.end[axis]` if `plane.normal[axis] >= 0.0` else `aabb.position[axis]`, noting Godot `Plane` normals point *outward* from frustum — verify sign: in Godot `Camera3D.get_frustum()`, plane normals point **outward**, so a point is inside when `plane.distance_to(p) <= 0.0`; therefore check the **negative** vertex `n` where `n[axis] = aabb.position[axis] if plane.normal[axis] >= 0.0 else aabb.end[axis]`, and reject if `plane.distance_to(n) > 0.0`!).
  - `_within_sphere(center: Vector3, aabb: AABB, radius: float) -> bool`: exact closest-point squared distance from `center` to `aabb` (`center.clamp(aabb.position, aabb.end).distance_squared_to(center) <= radius * radius`).

- [ ] **Step 2: Verify GDScript parse and frustum plane sign**

Run: `godot --headless --path . --editor --quit`
Expected: Exits 0 with zero `SCRIPT ERROR` or `ERROR:` lines referencing `flood.gd`.

- [ ] **Step 3: Commit Task 1**

```bash
git add game/world/flood.gd
git commit -m "feat(flood): replace flat ocean plane with pooled CDLOD quadtree and wave clock"
```

---

### Task 2: TDM Seascape Ocean Shader & Underwater Variant

**Files:**
- Modify: `game/look/atmosphere/flood_water.gdshader`
- Create: `game/look/atmosphere/flood_water_under.gdshader`
- Modify: `game/look/flood_material.tres`
- Modify: `game/look/underwater.gd`

**Interfaces:**
- Consumes:
  - Per-instance uniforms from Task 1: `patch_size`, `patch_grid_res`, `min_lod_morph_distance`, `max_lod_morph_distance`
  - Material uniforms from Task 1 & `AtmosphereDirector`: `sea_time`, `sea_height`, `sea_choppy`, `sea_freq`, `sea_water_color`, `sea_foam`, `water_color`, `sky_color`, `sky_horizon_color`, `sky_curve`, `caustic_strength`, `water_normal_tex`, `scene_color_tex`, `scene_color_ready`, `water_camera_in`, `depth_tex`, `absorption`, `refraction_intensity`, `shore_fade_depth`, `ssr_steps`, `ssr_max_distance`
  - Global atmosphere uniforms via `#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"`: `atmo_eval_fog()`, `atmo_sun_dir`
- Produces:
  - Complete displaced TDM Seascape ocean shader in `game/look/atmosphere/flood_water.gdshader`
  - Matching unshaded underwater surface shader `game/look/atmosphere/flood_water_under.gdshader`
  - Updated `game/look/flood_material.tres` with default Seascape uniform values
  - Updated `game/look/underwater.gd` using `flood_water_under.gdshader` and safe `water_normal_tex` fallback

- [ ] **Step 1: Implement Seascape vertex displacement & fragment shading in `game/look/atmosphere/flood_water.gdshader`**

Update `game/look/atmosphere/flood_water.gdshader`:
- Keep `shader_type spatial; render_mode blend_mix, cull_disabled, depth_draw_opaque;` and `#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"` (remove `water_waves.gdshaderinc` dependency or keep only `water_normal_tex` for underwater/caustics so `addons/dk_voxel` stays untouched).
- Declare the 4 CDLOD `instance uniform`s (`patch_size`, `patch_grid_res`, `min_lod_morph_distance`, `max_lod_morph_distance`) and the Seascape uniforms (`sea_time`, `sea_height`, `sea_choppy`, `sea_freq`, `sea_water_color : source_color`, `sea_foam`, `disp_fade_start = 350.0`, `disp_fade_end = 850.0`) alongside the existing reflection/refraction/fog/shore uniforms (`water_color`, `sky_color`, `sky_horizon_color`, `sky_curve`, `shore_fade_depth`, `absorption`, `refraction_intensity`, `caustic_strength`, `scene_color_tex`, `scene_color_ready`, `water_camera_in`, `depth_tex`, `ssr_steps`, `ssr_max_distance`, `water_normal_tex`).
- Implement TDM Seascape wave functions:
  - `const mat2 OCTAVE_M = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6));`
  - `sea_hash(vec2 p)` and `sea_noise(vec2 p)` (exact TDM cubic value noise in `[-1, 1]`)
  - `sea_octave(vec2 uv, float choppy)` (exact TDM choppy ridge wave)
  - `sea_height_geom(vec2 xz)` (3 octaves: `uv = xz; uv.x *= 0.75;`, `freq = sea_freq`, `amp = sea_height`, `choppy = sea_choppy`; each octave sums `sea_octave((uv + sea_time) * freq, choppy) + sea_octave((uv - sea_time) * freq, choppy)`, then `uv = OCTAVE_M * uv; freq *= 1.9; amp *= 0.22; choppy = mix(choppy, 1.0, 0.2);` — note: check GLSL matrix multiplication `uv *= octave_m` vs `OCTAVE_M * uv`: in GLSL `uv *= M` computes `uv * M` (row-vector * matrix = transpose(M) * uv), which is a rotated 2x scale either way; using `uv = uv * OCTAVE_M;` matches Shadertoy's `uv *= octave_m` literally!). Return `h - sea_height * 0.58` so average water surface centers on `flood.level`.
  - `sea_height_detail(vec2 xz, float dist)` (5 octaves, fading octaves `i = 2, 3, 4` smoothly to `0.0` via distance windows `[120..420]`, `[55..220]`, `[25..110]` so near waves are razor-sharp and far waves never alias/sparkle).
  - `sea_normal(vec2 xz, float dist, out float h_out)`: finite differences in `+X` and `+Z` with adaptive `eps = clamp(dist * 0.0022, 0.05, 1.5)`, returning normalized world normal `normalize(vec3(h0 - hx, eps, h0 - hz))`.
- Implement `vertex()`:
  1. Compute raw world position `vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;`.
  2. Compute `float vdist = length(wp - CAMERA_POSITION_WORLD);`.
  3. Compute FP-safe CDLOD morph:
     ```glsl
     float morph_span = max(max_lod_morph_distance - min_lod_morph_distance, 1e-4);
     float morph_factor = clamp((vdist - min_lod_morph_distance) / morph_span, 0.0, 1.0);
     vec2 grid_idx = round(UV * patch_grid_res);
     vec2 odd = mod(grid_idx, 2.0);
     vec2 morph_xz = odd * (patch_size / max(patch_grid_res, 1.0)) * morph_factor;
     wp.xz -= morph_xz;
     ```
  4. Evaluate `float disp_fade = 1.0 - smoothstep(disp_fade_start, disp_fade_end, vdist);` and `float h = sea_height_geom(wp.xz) * disp_fade;`. When `water_camera_in` is true, flatten displacement (`h = 0.0`).
  5. Apply `wp.y += h;`, transform back to local `VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;` (or `VERTEX.xz -= morph_xz / patch_size; VERTEX.y += h;` since the patch only translates and scales in XZ by `patch_size` with identity rotation — zero matrix inverse needed!), and pass `wpos = wp; wave_h = h;`.
- Implement `fragment()`:
  - Evaluate `cam_delta = wpos - CAMERA_POSITION_WORLD`, `frag_dist = length(cam_delta)`, `v = -cam_delta / max(frag_dist, 1e-4)`.
  - Compute `n` via `sea_normal(wpos.xz, frag_dist, h_detail)` (flipping if `!FRONT_FACING`). Gently pull grazing normals back toward `vec3(0, 1, 0)` when `reflect(-v, n).y < -0.02` so horizon reflections never turn black.
  - Active celestial direction for Seascape diffuse wrap: `vec3 l_dir = normalize(atmo_sun_dir.y >= 0.0 ? atmo_sun_dir : -atmo_sun_dir);` (fallback `normalize(vec3(0.0, 1.0, 0.8))` if length tiny).
  - Compute Seascape shading:
    - Fresnel: `float f_raw = clamp(1.0 - dot(n, v), 0.0, 1.0); float fresnel = min(f_raw * f_raw * f_raw, 0.65);`
    - Reflected sky: `vec3 refl = sky_reflection(reflect(-v, n));` (with optional SSR blend when `scene_color_ready && fresnel > 0.04`).
    - Refracted deep water base: `float diff = pow(clamp(dot(n, l_dir) * 0.4 + 0.6, 0.0, 1.0), 80.0); vec3 refr = water_color + diff * sea_water_color * 0.16;`
    - Crest subsurface glow (Seascape's signature translucency): `float atten = max(1.0 - dot(cam_delta, cam_delta) * 0.00016, 0.0); float crest = max(h_detail + sea_height * 0.25, 0.0); vec3 sss = sea_water_color * crest * 0.28 * atten;`
    - Subtle stormy whitecap foam: `float steep = clamp(1.0 - n.y, 0.0, 1.0); float foam_mask = smoothstep(0.55, 1.15, (h_detail / max(sea_height, 0.15)) * 0.65 + steep * 2.2) * sea_foam * (1.0 - smoothstep(140.0, 520.0, frag_dist));`
    - Shore depth fade using `depth_tex`: compute `depth_v = wpos.y - bed_world.y` and `shore_fade = smoothstep(0.0, max(shore_fade_depth, 6.0 * fwidth(depth_v)), depth_v)`.
    - Compose `ALBEDO`, `EMISSION`, `ALPHA` (supporting both `scene_color_ready` refraction path and plain-alpha path cleanly, blending foam tint toward sky-lit white, then applying `atmo_eval_fog(wpos, CAMERA_POSITION_WORLD)` identically to the previous shader).
    - Pass view-space `NORMAL`, `hl_normal`, `hl_dist = frag_dist`, `hl_weight = shore_fade * (1.0 - foam_mask * 0.7) * (1.0 - afog.a)` to `light()`.
- Implement `light()`:
  - Diffuse wrap contribution from directional lights + TDM-inspired distance-adaptive specular highlight:
    `float s = clamp(600.0 / max(hl_dist, 1.0), 28.0, 320.0); float nrm = (s + 8.0) / (PI * 8.0); float spec = pow(max(dot(reflect(-VIEW, hl_normal), LIGHT), 0.0), s) * nrm * 0.14;` scaled by `hl_weight * ATTENUATION * LIGHT_COLOR`.

- [ ] **Step 2: Create `game/look/atmosphere/flood_water_under.gdshader` and update `game/look/underwater.gd` & `game/look/flood_material.tres`**

- Create `game/look/atmosphere/flood_water_under.gdshader` (unshaded underwater surface shader):
  - `shader_type spatial; render_mode blend_mix, cull_disabled, depth_draw_opaque, unshaded;`
  - Declare the 4 CDLOD `instance uniform`s (`patch_size`, `patch_grid_res`, `min_lod_morph_distance`, `max_lod_morph_distance`) so Godot emits zero missing-instance-uniform warnings on pooled patches while submerged.
  - `#define WATER_UNSHADED` + `#include "res://addons/dk_voxel/water/voxel_water.gdshaderinc"`.
- Update `game/look/underwater.gd`:
  - Point `SHADER_UNDER` to `preload("res://game/look/atmosphere/flood_water_under.gdshader")`.
  - Preload `FALLBACK_NORMAL_TEX := preload("res://addons/dk_voxel/water/water_normal.tres")` and fall back to it if `flood.material.get_shader_parameter(&"water_normal_tex")` is null.
- Update `game/look/flood_material.tres`:
  - Add default Seascape shader parameters (`sea_time = 0.0`, `sea_height = 0.28`, `sea_choppy = 2.2`, `sea_freq = 0.12`, `sea_water_color = Color(0.32, 0.62, 0.48, 1)`, `sea_foam = 0.05`, `disp_fade_start = 350.0`, `disp_fade_end = 850.0`) while keeping `water_normal_tex` and existing parameters intact.

- [ ] **Step 3: Verify shader & script compilation in Godot headless**

Run: `godot --headless --path . --editor --quit`
Expected: Exits 0 with zero shader parse errors, zero `SCRIPT ERROR`, and zero `ERROR:` lines.

- [ ] **Step 4: Commit Task 2**

```bash
git add game/look/atmosphere/flood_water.gdshader game/look/atmosphere/flood_water_under.gdshader game/look/flood_material.tres game/look/underwater.gd
git commit -m "feat(water): implement TDM Seascape shader with CDLOD morphing and underwater variant"
```

---

### Task 3: Calm Day to Turbulent Night & Storm Wave Progression in `AtmosphereDirector`

**Files:**
- Modify: `game/look/atmosphere/atmosphere_state.gd`
- Modify: `game/look/atmosphere/atmosphere_director.gd`

**Interfaces:**
- Consumes:
  - `Flood.set_wave_state(height: float, choppy: float, speed: float, freq: float, crest_color: Color, foam_amount: float) -> void` (from Task 1)
  - `WeatherProfile.blend_profiles(...)` returning `water_wave_mul` (`thunder: 1.6`, `tempest: 1.85`, `cold: 1.15`, `heat: 0.75`)
- Produces:
  - New `AtmosphereState` fields: `sea_height`, `sea_choppy`, `sea_speed`, `sea_freq`, `sea_water_color`, `sea_foam`
  - Smooth day -> dusk -> night -> dawn wave progression in `AtmosphereDirector.KEYS` + weather front & squall amplification pushed to `city.flood.set_wave_state(...)` every frame

- [ ] **Step 1: Add Seascape wave fields to `game/look/atmosphere/atmosphere_state.gd`**

Under `# Flood water tint & surface animation`, add:
- `var sea_height := 0.28`
- `var sea_choppy := 2.2`
- `var sea_speed := 0.52`
- `var sea_freq := 0.12`
- `var sea_water_color := Color(0.32, 0.62, 0.48)`
- `var sea_foam := 0.05`

- [ ] **Step 2: Add day/night Seascape keyframe parameters and weather modulation in `game/look/atmosphere/atmosphere_director.gd`**

1. Extend each of the 9 dictionaries in `KEYS` with `sea_h`, `sea_chop`, `sea_spd`, `sea_freq`, `sea_crest`, `sea_foam`:
   - Morning (`u = 0.0`): `sea_h = 0.28, sea_chop = 2.2, sea_spd = 0.52, sea_freq = 0.12, sea_crest = Color(0.32, 0.62, 0.48), sea_foam = 0.05`
   - Noon (`u = 0.5`): `sea_h = 0.26, sea_chop = 2.1, sea_spd = 0.50, sea_freq = 0.12, sea_crest = Color(0.34, 0.68, 0.52), sea_foam = 0.04`
   - Late Afternoon (`u = 0.9`): `sea_h = 0.38, sea_chop = 2.6, sea_spd = 0.65, sea_freq = 0.125, sea_crest = Color(0.36, 0.58, 0.44), sea_foam = 0.08`
   - Dusk (`u = 1.25`): `sea_h = 0.58, sea_chop = 3.3, sea_spd = 0.88, sea_freq = 0.135, sea_crest = Color(0.30, 0.42, 0.40), sea_foam = 0.16`
   - Twilight (`u = 1.5`): `sea_h = 0.76, sea_chop = 3.9, sea_spd = 1.08, sea_freq = 0.14, sea_crest = Color(0.18, 0.28, 0.38), sea_foam = 0.25`
   - Early Night (`u = 2.0`): `sea_h = 0.95, sea_chop = 4.5, sea_spd = 1.30, sea_freq = 0.15, sea_crest = Color(0.12, 0.22, 0.36), sea_foam = 0.38`
   - Midnight (`u = 2.45`): `sea_h = 1.05, sea_chop = 4.8, sea_spd = 1.42, sea_freq = 0.155, sea_crest = Color(0.11, 0.20, 0.36), sea_foam = 0.44`
   - Pre-Dawn (`u = 2.917`): `sea_h = 0.65, sea_chop = 3.5, sea_spd = 0.92, sea_freq = 0.135, sea_crest = Color(0.24, 0.38, 0.42), sea_foam = 0.18`
   - Dawn (`u = 3.0`): `sea_h = 0.36, sea_chop = 2.5, sea_spd = 0.62, sea_freq = 0.125, sea_crest = Color(0.32, 0.56, 0.46), sea_foam = 0.08`
2. In `_update_frame()`, compute blended weather & squall wave multipliers from `prof[&"water_wave_mul"]` and `squall_f`:
   - `var wave_mul := float(prof[&"water_wave_mul"])`
   - `var storm_surge := lerpf(1.0, 1.18, squall_f * ramp)` (extra surge during active night squalls)
   - `state.sea_height = clampf(float(k.sea_h) * lerpf(1.0, wave_mul, 0.45) * storm_surge, 0.15, 1.35)`
   - `state.sea_choppy = clampf(float(k.sea_chop) * lerpf(1.0, wave_mul, 0.25) + squall_f * ramp * 0.35, 1.6, 5.2)`
   - `state.sea_speed = clampf(float(k.sea_spd) * lerpf(1.0, wave_mul, 0.35) * lerpf(1.0, 1.15, squall_f * ramp), 0.35, 1.85)`
   - `state.sea_freq = clampf(float(k.sea_freq) * lerpf(1.0, wave_mul, 0.12), 0.10, 0.18)`
   - `state.sea_water_color = k.sea_crest`
   - `state.sea_foam = clampf(float(k.sea_foam) * lerpf(1.0, wave_mul, 0.65) + squall_f * ramp * 0.18, 0.0, 0.75)`
3. In the flood material update block of `_update_frame()`, call:
   `city.flood.set_wave_state(state.sea_height, state.sea_choppy, state.sea_speed, state.sea_freq, state.sea_water_color, state.sea_foam)`
   (while retaining `sky_color`, `sky_horizon_color`, `set_base_water_color`, `caustic_strength`, and `wave_strength` updates).

- [ ] **Step 3: Verify headless parse/load and inspect all modified files**

Run: `godot --headless --path . --editor --quit`
Expected: Exits 0 with zero `SCRIPT ERROR` or `ERROR:` lines.

- [ ] **Step 4: Commit Task 3**

```bash
git add game/look/atmosphere/atmosphere_state.gd game/look/atmosphere/atmosphere_director.gd
git commit -m "feat(atmosphere): drive calm-day to turbulent-night Seascape wave parameters"
```
