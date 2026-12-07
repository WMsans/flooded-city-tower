# Day–Night Cycle & Cel Lighting Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Drive a continuous, readable day–dusk–moonlit-night–dawn cycle from `RunClock` by orbiting a Sun and Moon across a tilted sky arc, updating sky/fog/water continuously, and making the post-process cel shader exposure- and tint-aware with HDR emissive preservation.

**Architecture:** `RunClock` exposes normalized phase progress (`0..1`). `CityWorld` gains a `Moon` `DirectionalLight3D` and exposes `underwater` (`FloodUnderwater`), which protects underwater fog while accepting air-fog updates. `CelEffect` (`cel_outline.glsl`) gains 44 bytes of std430-aligned push constants (`lum_gain`, `output_scale`, `shadow_tint`, `highlight_tint`) plus an HDR emissive pass-through so dim phases keep crisp cel bands and genuine darkness while fires, the Core, and climber eyes pop. `sky.gd` evaluates a continuous keyframed curve every frame, moving Sun/Moon on opposite halves of a 27°-tilted orbital plane with a zero-energy shadow handoff at twilight.

**Tech Stack:** Godot 4.7, GDScript, GLSL 450 compute (`cel_outline.glsl`), `ProceduralSkyMaterial`, `voxel_water.gdshaderinc`, headless `TestLib` (`tests/run.sh`).

**Spec:** [2026-12-07-day-night-cycle-design.md](../specs/2026-12-07-day-night-cycle-design.md)

## Global Constraints

- All edits stay inside `flooded-city-tower`; `/Users/jeremyzhao/Development/godot/dk-voxel-engine` is untouched (`ENGINE_VERSIONS.md`).
- No HUD clock or numeric timer.
- `RunClock` default durations (`DAY: 300.0`, `DUSK: 60.0`, `NIGHT: 180.0`), `phase_changed` signal, flood rise, and swarm schedule stay unchanged.
- At most one shadow-casting `DirectionalLight3D` active at any instant; zero extra compute passes (M1 60 fps budget).
- `cel_outline.glsl` push-constant block must stay `<= 128` bytes and std430-aligned; daytime defaults (`lum_gain = 1.0`, `output_scale = 1.0`, `shadow_tint = Color.WHITE`, `highlight_tint = Color.WHITE`) preserve the existing daytime cel look.
- Headless tests run via `./tests/run.sh <name>` and must print `0 failed` with no `SCRIPT ERROR`, `Parse Error`, or `ERROR:`.

## Review Focus

1. **Diving across a lighting transition:** Player dives at Dusk and surfaces at Night — `FloodUnderwater` must not let `sky.gd` overwrite underwater fog, and surfacing must restore the *new* Night air fog color, not stale Dusk fog (pinned in Task 1 & Task 3).
2. **Sub-horizon light & double shadow casters:** Across the entire cycle (including twilight crossfade), neither `Sun` nor `Moon` may have `light_energy > 0` when pointing upward from below the horizon (`global_basis.z.y <= 0`), and both must never have `shadow_enabled == true` at the same time (pinned in Task 3).
3. **Boundary clock states:** Before `clock.start()`, at `DAWN` (no `durations[DAWN]` entry), or with zero/short custom `durations`, `phase_progress()` must return a finite value in `[0.0, 1.0]` without dividing by zero, and `sky.gd` must apply the initial morning state on `_ready()` (pinned in Task 1 & Task 3).
4. **Headless / missing compositor safety:** `sky.gd` and `city_world.gd` must work with no `RenderingDevice` (headless) and when no `CelEffect` is present (pinned in Task 2 & Task 3).
5. **Creative mode without a `RunClock` and scrub bounds:** `CreativeMode` must still work in scenes with no `RunClock` (like `test_creative.gd`), and `[` / `]` must clamp cleanly within `DAY 0.0 .. DAWN 0.0` (pinned in Task 4).

---

### Task 1: Clock Progress, Moon Rig & Underwater Fog Sync

**Files:**
- Modify: `game/run/run_clock.gd`
- Modify: `game/look/underwater.gd`
- Modify: `game/world/city_world.tscn`
- Modify: `game/world/city_world.gd`
- Create: `tests/test_sky.gd`

**Interfaces:**
- Consumes: existing `RunClock`, `FloodUnderwater`, `CityWorld`, `CelEffect.light()`.
- Produces:
  - `RunClock.phase_progress() -> float` (elapsed fraction `[0.0, 1.0]` of current phase; `0.0` before `start()` in `DAY`, `1.0` at `DAWN`).
  - `RunClock.set_phase_progress(target_phase: int, progress: float) -> void` (clamps phase to `DAY..DAWN` and progress to `0.0..1.0`, sets `phase` and `_left` consistently).
  - `RunClock.step_time(delta_seconds: float) -> void` (advances or rewinds across `DAY`/`DUSK`/`NIGHT`/`DAWN` clamping at `[DAY 0.0, DAWN 0.0]`).
  - `FloodUnderwater.is_underwater() -> bool` and `FloodUnderwater.set_air_fog_color(c: Color) -> void`.
  - `CityWorld.moon: DirectionalLight3D` and `CityWorld.underwater: FloodUnderwater`.

- [ ] **Step 1: Write failing tests in `tests/test_sky.gd`**

Create `tests/test_sky.gd` extending `TestLib` with checks for:
- `RunClock`: before `start()` `phase_progress() == 0.0`; after `start()` with `durations = {DAY: 10.0, DUSK: 4.0, NIGHT: 8.0}`, `set_phase_progress(RunClock.DAY, 0.25)` leaves `left() ≈ 7.5` and `phase_progress() ≈ 0.25`; `step_time(9.5)` advances into `DUSK` at progress `0.5`; `step_time(-20.0)` clamps at `DAY` progress `0.0`; `step_time(100.0)` clamps at `DAWN` with `phase_progress() == 1.0`; zero duration returns `1.0` with no NaN.
- `CityWorld`: `city.sun` and `city.moon` are both `DirectionalLight3D` instances; `city.underwater` is `FloodUnderwater`.
- `FloodUnderwater`: above water, `set_air_fog_color(Color(0.2, 0.3, 0.4))` updates `environment.fog_light_color`; when camera dives below `flood.level`, `is_underwater()` is true and `environment.fog_light_color == FloodUnderwater.FOG_COLOR`; calling `set_air_fog_color(Color(0.05, 0.06, 0.12))` while submerged keeps `environment.fog_light_color == FloodUnderwater.FOG_COLOR`; surfacing restores `Color(0.05, 0.06, 0.12)`.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh sky`
Expected: FAIL (missing `phase_progress`, `moon`, `set_air_fog_color`).

- [ ] **Step 3: Implement `RunClock` progress API in `game/run/run_clock.gd`**

Add:
- `phase_progress() -> float`: returns `1.0` if `phase == DAWN`; otherwise reads `dur := float(durations.get(phase, 0.0))`, returns `1.0` if `dur <= 0.0`, returns `0.0` if not `running` and `_left <= 0.0` and `phase == DAY`, else `clampf(1.0 - _left / dur, 0.0, 1.0)`.
- `set_phase_progress(target_phase: int, progress: float) -> void`: clamps `target_phase` to `[DAY, DAWN]` and `progress` to `[0.0, 1.0]`; sets `phase = target_phase` (triggers normal setter/signal if phase changed; guard `if v == NIGHT and flood:` in the `phase` setter so standalone tests without a `Flood` node don't crash), then sets `_left = float(durations.get(phase, 0.0)) * (1.0 - progress)` (or `0.0` at `DAWN`).
- `step_time(delta_seconds: float) -> void`: converts `(phase, phase_progress())` to total elapsed seconds across `[DAY, DUSK, NIGHT]`, adds `delta_seconds`, clamps to `[0.0, total_duration]`, maps back to `(target_phase, target_progress)` (`DAWN` when at `total_duration`), and calls `set_phase_progress()`. Note: only starts flood rise via normal `phase = NIGHT` setter when entering `NIGHT`.

- [ ] **Step 4: Implement `FloodUnderwater` air-fog sync in `game/look/underwater.gd`**

Add:
- `is_underwater() -> bool` returning `_under`.
- `set_air_fog_color(c: Color) -> void`: if `_under`, stores `_saved[&"fog_light_color"] = c`; otherwise sets `environment.fog_light_color = c` (when `environment != null`).

- [ ] **Step 5: Add `Moon` to `game/world/city_world.tscn` and wire `CityWorld`**

- In `game/world/city_world.tscn`:
  - Add `[node name="Moon" type="DirectionalLight3D" parent="."]` next to `Sun` with cool pale moonlight default `light_color = Color(0.65, 0.78, 1.0, 1)`, `light_energy = 0.0`, `shadow_enabled = false`, `shadow_bias = 0.04`, `shadow_normal_bias = 1.4`, `directional_shadow_mode = 1`, `directional_shadow_max_distance = 220.0`.
  - Set `directional_shadow_max_distance = 220.0` on `Sun` as well so long grazing shadows at morning/dusk don't clip abruptly near the tower.
- In `game/world/city_world.gd`:
  - Add `@onready var moon: DirectionalLight3D = $Moon` and `@onready var underwater: FloodUnderwater = $Underwater`.
  - In `_build_look()`, after `effect.light(world.material, sun, environment)`, set `moon.light_specular = 0.0`.

- [ ] **Step 6: Run tests to verify Task 1 passes**

Run: `./tests/run.sh sky run water`
Expected: `0 failed` on `sky`, `run`, and `water`.

- [ ] **Step 7: Commit Task 1**

```bash
git add docs/superpowers/specs/2026-12-07-day-night-cycle-design.md docs/superpowers/plans/2026-12-07-day-night-cycle.md game/run/run_clock.gd game/look/underwater.gd game/world/city_world.tscn game/world/city_world.gd tests/test_sky.gd
git commit -m "feat(sky): add clock progress API, Moon rig, and underwater-safe fog sync"
```

---

### Task 2: Exposure-Normalized Cel Pass (`CelEffect` + `cel_outline.glsl`)

**Files:**
- Modify: `game/look/cel/cel_effect.gd`
- Modify: `game/look/cel/cel_outline.glsl`
- Modify: `tests/test_sky.gd`

**Interfaces:**
- Consumes: existing `CelEffect` compositor effect and `cel_ramp.tres`.
- Produces:
  - `CelEffect` exported properties:
    - `@export var lum_gain := 1.0`
    - `@export var output_scale := 1.0`
    - `@export var shadow_tint := Color.WHITE`
    - `@export var highlight_tint := Color.WHITE`
  - Updated `cel_outline.glsl` push-constant layout (96 bytes total, std430-aligned) with exposure scaling, shadow/highlight tint, `output_scale`, and HDR emissive pass-through (`smoothstep(0.55, 1.1, lum)`).

- [ ] **Step 1: Add failing `CelEffect` property & shader-compilation checks to `tests/test_sky.gd`**

Extend `tests/test_sky.gd` to instantiate/locate `CelEffect` on `city.world_environment.compositor` and assert:
- `cel.lum_gain == 1.0`, `cel.output_scale == 1.0`, `cel.shadow_tint == Color.WHITE`, `cel.highlight_tint == Color.WHITE`.
- Setting `cel.lum_gain = 3.0`, `cel.output_scale = 0.3`, `cel.shadow_tint = Color(0.5, 0.6, 0.9)`, `cel.highlight_tint = Color(0.8, 0.9, 1.0)` persists cleanly.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh sky`
Expected: FAIL (properties do not exist on `CelEffect`).

- [ ] **Step 3: Update `game/look/cel/cel_outline.glsl`**

Extend `Params` push constant block (std430, exact 96 bytes):
```glsl
layout(push_constant, std430) uniform Params {
	vec4 outline_color;     // 0..15
	ivec2 size;             // 16..23
	float thickness;        // 24..27
	float depth_threshold;  // 28..31
	float color_threshold;  // 32..35
	float leaf_bump_px;     // 36..39
	float proj_wz;          // 40..43
	float proj_zz;          // 44..47
	int write_copy;         // 48..51
	float lum_gain;         // 52..55
	float output_scale;     // 56..59
	float pad0;             // 60..63
	vec4 shadow_tint;       // 64..79 (linear rgb, a unused)
	vec4 highlight_tint;    // 80..95 (linear rgb, a unused)
} p;
```
Replace the cel block (lines 128–134) with:
```glsl
	vec3 col = color(m);
	if (depth(m) > 0.0) { // sky stays smooth
		float lum = max(dot(col, vec3(0.2126, 0.7152, 0.0722)), 1e-4);
		float x = clamp(pow(lum * p.lum_gain, 1.0 / 2.2), 0.0, 1.0);
		int w = textureSize(ramp, 0).x;
		vec3 ramp_lin = srgb_to_linear(texelFetch(ramp, ivec2(min(int(x * float(w)), w - 1), 0), 0).rgb);
		vec3 tint = mix(p.shadow_tint.rgb, p.highlight_tint.rgb, x);
		vec3 cel_col = col / lum * ramp_lin * tint * p.output_scale;
		// Preserve HDR emissives (burning embers, Core heart, climber eyes) so they glow and bloom at night.
		float emissive = smoothstep(0.55, 1.1, lum);
		col = mix(cel_col, col, emissive);
	}
```

- [ ] **Step 4: Update `game/look/cel/cel_effect.gd`**

- Add `@export var lum_gain := 1.0`, `@export var output_scale := 1.0`, `@export var shadow_tint := Color.WHITE`, `@export var highlight_tint := Color.WHITE`.
- In `_render_callback()`, pack the matching 96-byte push constant buffer (converting `shadow_tint` and `highlight_tint` via `.srgb_to_linear()` so inspector/GDScript sRGB colors apply linearly in shader space):
  - After `PackedInt32Array([int(copy.is_valid())])`, append:
    - `PackedFloat32Array([lum_gain, output_scale, 0.0]).to_byte_array()`
    - `PackedFloat32Array([st.r, st.g, st.b, 1.0, ht.r, ht.g, ht.b, 1.0]).to_byte_array()`

- [ ] **Step 5: Verify headless tests and real-renderer shader compilation**

Run: `./tests/run.sh sky`
And run a brief non-headless Godot load check (quits after 5 frames) to confirm `cel_outline.glsl` compiles to SPIR-V with zero Vulkan/RD validation errors on the real renderer.
Expected: `0 failed` and zero shader/RD errors.

- [ ] **Step 6: Commit Task 2**

```bash
git add game/look/cel/cel_effect.gd game/look/cel/cel_outline.glsl tests/test_sky.gd
git commit -m "feat(cel): add exposure-normalized cel pass with dynamic tint and HDR emissive pass-through"
```

---

### Task 3: Continuous Day–Night Sky Controller (`game/look/sky.gd`)

**Files:**
- Modify: `game/look/sky.gd`
- Modify: `tests/test_sky.gd`

**Interfaces:**
- Consumes: `RunClock.phase`, `RunClock.phase_progress()`, `CityWorld.sun`, `CityWorld.moon`, `CityWorld.environment`, `CityWorld.flood`, `CityWorld.underwater.set_air_fog_color()`, `CelEffect` (`lum_gain`, `output_scale`, `shadow_tint`, `highlight_tint`), `voxel_water.gdshaderinc` uniforms (`sky_color`, `sky_horizon_color`, `water_color`, `caustic_strength`, `wave_strength`).
- Produces:
  - `Sky` (`class_name DaySky` or script on `Sky` node):
    - `apply_cycle(phase: int, progress: float) -> void` (purely deterministic update for any `(phase, progress)` — called in `_ready()` and every `_process()`).
    - `static func body_direction(orbit_angle: float) -> Vector3` (unit vector toward celestial body on the 27°-tilted east→south→west plane: `cos(a)` in `+X`, `sin(a) * cos(TILT)` in `+Y`, `sin(a) * sin(TILT)` in `+Z`).

- [ ] **Step 1: Write failing cycle tests in `tests/test_sky.gd`**

Add comprehensive assertions to `tests/test_sky.gd` driving `Sky` across a full run (`DAY`, `DUSK`, `NIGHT`, `DAWN`):
1. **Initial state on `_ready()`:** Before `clock.start()`, Sun is already positioned in the eastern morning sky (`sun.global_basis.z.x > 0.5`, `sun.global_basis.z.y > 0.15`), `sun.shadow_enabled == true`, `moon.shadow_enabled == false`, `moon.light_energy == 0.0`.
2. **Sun arc during `DAY`:** At `DAY 0.0` Sun is east (`z.x > 0.5`), at `DAY 0.5` Sun peaks high in the south (`z.y > 0.8`, `abs(z.x) < 0.1`, `z.z > 0.25`), at `DAY 1.0` Sun is west (`z.x < -0.5`).
3. **Dense sweep invariant (120 samples across `DAY`, `DUSK`, `NIGHT`, `DAWN`):**
   - Whenever `sun.global_basis.z.y <= 0.0`, `sun.light_energy == 0.0` (never lights from underground).
   - Whenever `moon.global_basis.z.y <= 0.0`, `moon.light_energy == 0.0`.
   - `not (sun.shadow_enabled and moon.shadow_enabled)` at every single sample (never two directional shadow casters).
   - Every time `shadow_enabled` flips from Sun to Moon (or Moon to Sun), the light losing shadows has `light_energy <= 0.01` (pop-free handoff).
4. **Moonlit Night:** At `NIGHT 0.5`, Moon is high overhead (`moon.global_basis.z.y > 0.8`), `moon.shadow_enabled == true`, `moon.light_energy >= 0.3`, `sun.light_energy == 0.0`, `cel.output_scale < 0.5`, `cel.lum_gain > 1.5`, and water `sky_color` & `sky_horizon_color` luminance are far darker than noon (`< 0.35`).
5. **Dawn:** At `DAWN`, Sun is back above the eastern horizon (`sun.global_basis.z.x > 0.5`, `sun.global_basis.z.y > 0.15`), `sun.shadow_enabled == true`, `moon.light_energy == 0.0`.
6. **Underwater fog protection across phase transition:** Dive camera below flood at `DUSK 0.5`, advance to `NIGHT 0.5` via `apply_cycle`, assert `environment.fog_light_color == FloodUnderwater.FOG_COLOR` while submerged; surface camera and assert `environment.fog_light_color` equals the Night air fog color (not Dusk or Day).

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh sky`
Expected: FAIL (`apply_cycle` missing, sun never moves).

- [ ] **Step 3: Implement continuous `game/look/sky.gd`**

Design of `game/look/sky.gd`:
- Normalize `(phase, progress)` onto a single continuous cycle scalar `u` in `[0.0, 4.0]`:
  - `DAY`: `u = progress` (`0.0` morning → `0.5` noon → `1.0` late afternoon)
  - `DUSK`: `u = 1.0 + progress` (`1.0` golden hour → `1.5` horizon sunset/twilight handoff → `2.0` moonrise / nightfall)
  - `NIGHT`: `u = 2.0 + progress` (`2.0` early night → `2.5` midnight → `3.0` pre-dawn)
  - `DAWN`: `u = 3.0` (or smoothly settles to `3.0` sunrise; Sun ~15° east)
- Orbital angle `sun_angle` (radians, `0 = +X` east horizon, `PI/2 = peak south`, `PI = -X` west horizon):
  - `DAY` (`0..1`): `lerpf(deg_to_rad(15.0), deg_to_rad(165.0), progress)` (peaking at `PI/2` = `63°` elevation with `TILT = deg_to_rad(27.0)`).
  - `DUSK` (`0..1`): `lerpf(deg_to_rad(165.0), deg_to_rad(195.0), progress)` (Sun crosses `180°` west horizon and Moon at `sun_angle - PI` crosses `0°` east horizon together at `DUSK 0.5`).
  - `NIGHT` (`0..1`): `lerpf(deg_to_rad(195.0), deg_to_rad(375.0), progress)` (Moon arcs `15°` east → `90°` high south → sets at `180°` west around `NIGHT 0.917`, while Sun breaks the eastern horizon for pre-dawn first light and reaches `15°` east continuously at `NIGHT 1.0 == DAWN` with zero angle jump!).
  - `DAWN`: `deg_to_rad(375.0)` (equivalent to `15°` east, continuous with `NIGHT 1.0`; Moon at `195°`, below horizon).
  - *Note on horizon deadband for pop-free handoff:* multiply `sun_energy` by `smoothstep(0.015, 0.14, sun_dir.y)` and `moon_energy` by `smoothstep(0.015, 0.14, moon_dir.y)`. Then:
    - When `sun_dir.y <= 0.015` (~0.86°), `sun.light_energy == 0.0`.
    - When `moon_dir.y <= 0.015` (~0.86°), `moon.light_energy == 0.0`.
    - Shadow ownership: `var sun_active := sun_dir.y >= moon_dir.y`, so at `DUSK 0.5` (`sun_dir.y == moon_dir.y == 0.0`), BOTH energies are strictly `0.0` when `sun.shadow_enabled` flips off and `moon.shadow_enabled` flips on! Zero pop, zero sub-horizon light, always 1 shadow caster!
- Orient each `DirectionalLight3D` via `Basis.looking_at(-dir, Vector3.UP)` (so `+Z` points to `dir`, `-Z` shines along `-dir`; safe because `dir` stays ≥ 27° away from `Vector3.UP` on the tilted plane).
- Keyframed look table (interpolated linearly between adjacent stops in `u`: Morning `0.0`, Noon `0.5`, Afternoon `0.85`, Dusk `1.2`, Twilight `1.5`, Early Night `2.0`, Midnight `2.5`, Pre-dawn `2.95`, Dawn `3.0`) storing:
  - `sun_energy`, `sun_color`, `moon_energy`, `moon_color`
  - `sky_top`, `sky_horizon`, `ground_bottom`, `ground_horizon`
  - `ambient_color`, `ambient_energy`, `fog_color`
  - `water_color`, `caustic_strength`, `wave_strength`
  - `cel_gain`, `cel_scale`, `cel_shadow_tint`, `cel_highlight_tint`
- Update `flood.material` (`sky_color`, `sky_horizon_color`, `water_color`, `caustic_strength`, `wave_strength`), `city.underwater.set_air_fog_color(fog_color)`, `ProceduralSkyMaterial`, `Environment`, and `CelEffect` (cached from `city.world_environment.compositor` when present).
- Call `apply_cycle(clock.phase, clock.phase_progress())` in `_ready()` and `_process(_dt)`.

- [ ] **Step 4: Run tests to verify Task 3 passes**

Run: `./tests/run.sh sky run`
Expected: `0 failed` on both `sky` and `run`.

- [ ] **Step 5: Commit Task 3**

```bash
git add game/look/sky.gd tests/test_sky.gd
git commit -m "feat(sky): continuous tilted sun/moon day-night cycle with cel and water sync"
```

---

### Task 4: Creative-Mode Time Scrub & Visual Verification

**Files:**
- Modify: `game/debug/creative.gd`
- Modify: `game/debug/creative_ui.gd`
- Modify: `tests/test_creative.gd`
- Modify (if visual tuning requires): `game/look/sky.gd`, `game/world/city_world.tscn`

**Interfaces:**
- Consumes: `RunClock.step_time(delta_seconds)`, `RunClock.phase`, `RunClock.phase_progress()`.
- Produces:
  - `CreativeMode.clock: RunClock` (optional, discovered via scene tree like `world`/`bridge`).
  - `CreativeMode.step_time(delta_seconds: float) -> bool` (steps clock by `delta_seconds` if present, refreshes readout; returns whether a clock was stepped).
  - `[` (`KEY_BRACKETLEFT`) steps `-30.0` s and `]` (`KEY_BRACKETRIGHT`) steps `+30.0` s while CreativeMode (`F1`) is on.

- [ ] **Step 1: Add failing tests to `tests/test_creative.gd`**

In `tests/test_creative.gd`:
- Verify existing scene (no `RunClock`) still wires and runs cleanly with `mode.clock == null` and `mode.step_time(30.0) == false`.
- Add a `RunClock` (with `Flood` or short durations) and verify `mode.step_time(60.0)` advances the clock and updates the readout without error.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh creative`
Expected: FAIL (`step_time` does not exist on `CreativeMode`).

- [ ] **Step 3: Implement creative time scrub in `game/debug/creative.gd` and `game/debug/creative_ui.gd`**

- In `creative.gd`:
  - Add `const TIME_STEP := 30.0` and `var clock: RunClock`.
  - In `_wire()`, discover `RunClock` if present (do NOT require it in `_wire()`'s return value).
  - In `_unhandled_input()`, when `on` and key pressed: `KEY_BRACKETLEFT` calls `step_time(-TIME_STEP)`, `KEY_BRACKETRIGHT` calls `step_time(TIME_STEP)` and marks input handled.
  - Add `step_time(delta_seconds: float) -> bool` calling `clock.step_time(delta_seconds)` and `_refresh()`.
  - Pass optional time label (`"DAY 42%"` etc., or `""` when no clock) to `ui.set_readout(pick, brush, time_label)`.
- In `creative_ui.gd`:
  - Update `set_readout(pick: String, brush: float, time_label := "") -> void` to append ` · <time_label>` and `[/]: time` hint when `time_label != ""`.

- [ ] **Step 4: Run headless creative & sky tests**

Run: `./tests/run.sh creative sky run`
Expected: `0 failed` on all three.

- [ ] **Step 5: Real-renderer visual verification & tuning**

Write a throwaway screenshot capture script in the scratch directory (not committed to the repo) that loads `game/main.tscn` with a real renderer, positions a camera overlooking the foundation, Tower Core, surrounding ruined towers, flood water, and a spawned climber + lit timber fire, and captures PNG screenshots at:
1. Morning (`DAY 0.05`)
2. Noon (`DAY 0.50`)
3. Late Afternoon (`DAY 0.90`)
4. Dusk (`DUSK 0.25`)
5. Twilight handoff (`DUSK 0.50`)
6. Moonlit Midnight (`NIGHT 0.50`)
7. Dawn (`DAWN 0.0`)

Inspect every screenshot using `read_file`:
- Confirm sun disc / moon disc move visibly across the sky.
- Confirm crisp cel bands at Morning, Noon, Dusk, and Moonlit Night (no grey washout, no single-band collapse, no double-band artifacts).
- Confirm Core heart, climber eyes, and fire glow warmly and vividly against moonlit blue night.
- Confirm water reflections and fog match the sky at every phase (no blue noon ocean at midnight).
- Confirm clean shadows with no acne/clipping at low angles.
- If any keyframe color/gain/scale/bias needs tuning, adjust `game/look/sky.gd` / `city_world.tscn` and re-capture to verify.

- [ ] **Step 6: Run the full headless test suite**

Run: `./tests/run.sh`
Expected: every test in `tests/run.sh` prints `0 failed`, exit code `0`.

- [ ] **Step 7: Commit Task 4**

```bash
git add game/debug/creative.gd game/debug/creative_ui.gd tests/test_creative.gd game/look/sky.gd game/world/city_world.tscn
git commit -m "feat(sky): add creative time scrub and tune day-night lighting curves"
```
