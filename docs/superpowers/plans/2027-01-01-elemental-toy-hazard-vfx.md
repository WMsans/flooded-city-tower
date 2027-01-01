# Elemental Toy & Hazard VFX Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace missing, placeholder-cone, and untextured square-quad VFX across all 19 elemental hazards and toys with one organic, BotW-inspired textured elemental VFX kit backed by `All In 1 Vfx Toolkit v2.1.unitypackage`.

**Architecture:** Extract 9 curated `<= 256×256` PNG sprites/noises into `game/look/vfx/textures/` (reusing the 13 existing textures in `game/look/atmosphere/textures/`), add three cel/fog-compatible shaders (`elemental_sprite_add.gdshader`, `elemental_sprite_mix.gdshader`, `elemental_surface.gdshader`), build a shared `ElementalVfx` factory + `ElectricArcRig` procedural ribbon node under `game/look/vfx/`, wire one frame-level `ElementalVfx.update_atmosphere(state)` call in `AtmosphereDirector`, gate `ToyProp` VFX on `encased == false`, and migrate all 19 elemental hazards and toys onto the shared kit with full state-transition feedback.

**Tech Stack:** Godot 4 (Forward Plus), GDScript, GLSL spatial shaders (`atmosphere_fog.gdshaderinc`, `soft_mist.gdshader`, `lightning_bolt.gdshader`), Pillow (one-off Python extraction from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage`).

**Spec:** [docs/superpowers/specs/2027-01-01-elemental-toy-hazard-vfx-design.md](../specs/2027-01-01-elemental-toy-hazard-vfx-design.md)

## Global Constraints

- **All 19 elemental hazards & toys in scope:** `LavaPoolHazard`, `BlazingBrazier`, `CampfireToy`, `ShipBoilerToy`, `ArcPylonHazard`, `ElectrifiedGrateHazard`, `SparkBoxToy`, `HeavyBatteryToy`, `RubberBumperToy`, `CryoVentHazard`, `CryoTankToy`, `IceCoreToy`, `SteamLeakHazard`, `OilSeepHazard`, `FuelDrumToy`, `PressureTankToy`, `SuspendedLoadHazard` (fuel variant only), `ThornVinesHazard`, `WindFanToy`.
- **Out of scope:** `BrittleSlabHazard`, `HeavySteelCapToy`, `BalanceBeamHazard`, non-fuel `SuspendedLoadHazard` steel crate; zero gameplay/damage/radius/siphon rule changes.
- **Purely organic / diegetic VFX:** Zero arcade ground rings/decals, zero flat translucent cylinder plumes, zero untextured solid-color square particle quads.
- **Atmospheric fog & cel hygiene:**
  - `elemental_sprite_add.gdshader` (`blend_add`) attenuates by `(1.0 - fog_eval.a)`.
  - `elemental_sprite_mix.gdshader` (`blend_mix`) blends via `mix(col, fog_eval.rgb, fog_eval.a)`.
  - `elemental_surface.gdshader` is **opaque** (`cull_back`, no `ALPHA`, **no** `atmo_apply_fog()`) with explicit `ROUGHNESS = 0.40; SPECULAR = 0.0;` (avoiding `leaf_seed.glsl > 0.91` and `cel_outline.glsl >= 0.5`).
  - `AtmosphereDirector` updates non-emissive cached materials once per frame via `ElementalVfx.update_atmosphere(state)` (night readability floor `0.42`, `flood_y = state.flood_level - 0.1`).
- **Lean texture budget & alpha hygiene:** 9 newly extracted PNGs (`<= 256×256`) in `game/look/vfx/textures/`; sprite masks normalized to white RGB `(255, 255, 255)` with shape opacity in Alpha; seamless RGB grayscale for noise maps.
- **Lazy live-only VFX & proxy/encased safety:** Build particle emitters and `ElectricArcRig` on first live unencased `_apply_mode()` (guarded by `_vfx_built`); distant proxies (`proxy_mode = true`) and buried toys (`encased = true`) keep `vfx_root.visible = false` and zero active emitters. Keep `Vfx` (`Node3D`) on every `.tscn` toy (`tests/verify_toys_and_scatter.gd` contract).
- **Targeted testing rule (`AGENTS.md`):** Do not run tests before implementing or after every small step; write and run the focused verification suite (`tests/verify_elemental_vfx.gd`) plus existing targeted hazard/toy tests once the whole plan's implementation is complete.

## Review Focus

1. **Encased buried toys leaking VFX through solid crusts:** `encased == true` toys (`WindFanToy`, `PressureTankToy`, `SparkBoxToy`, `CryoTankToy`, `FuelDrumToy`, `RubberBumperToy`) must keep VFX unbuilt/disabled until `probe_encased()` breaches the crust and flips `encased = false`, at which point VFX must wake immediately. (Pinned in Task 8)
2. **Per-instance `OilSeepHazard` `freeze_mix` isolation:** Freezing one `OilSeepHazard` (`_freeze_inert()`) must set `freeze_mix = 1.0` only on that basin's `ShaderMaterial`, never mutating other unfrozen `OilSeepHazard` instances. (Pinned in Task 8)
3. **Post-ready `setup()` alignment on walls/ceilings:** Calling `setup()` after `add_child()` with a horizontal or ceiling `surface_normal` on `CryoVentHazard`, `SteamLeakHazard`, and `ThornVinesHazard` must orient their built VFX roots cleanly along `surface_normal`. (Pinned in Task 8)
4. **Idempotent `_apply_mode()` and clean proxy/clear/deplete shutdown:** Repeated `_apply_mode()` calls must never duplicate VFX child nodes, and transitioning to `proxy_mode = true`, `cleared_flag = true`, or `depleted = true` must disable all emitters and `ElectricArcRig.active`. (Pinned in Task 8)
5. **Shader contract hygiene (no double-fog, no cel/leaf roughness traps, valid texture loads):** Every extracted PNG loads as a valid `Texture2D`, every live elemental emitter binds a non-null `ShaderMaterial` + texture (zero untextured `StandardMaterial3D` quads), and `elemental_surface.gdshader` keeps opaque mode with `ROUGHNESS = 0.40` and no `atmo_apply_fog()`. (Pinned in Task 8)

---

### Task 1: Curate & Extract 9 Elemental VFX Textures from `All In 1 Vfx Toolkit v2.1.unitypackage`

**Files:**
- Create: `game/look/vfx/textures/flame_tongue.png` (+ `.import`)
- Create: `game/look/vfx/textures/ember_spark.png` (+ `.import`)
- Create: `game/look/vfx/textures/electric_zap.png` (+ `.import`)
- Create: `game/look/vfx/textures/snowflake_crystal.png` (+ `.import`)
- Create: `game/look/vfx/textures/oil_droplet.png` (+ `.import`)
- Create: `game/look/vfx/textures/briar_spore.png` (+ `.import`)
- Create: `game/look/vfx/textures/steam_streak.png` (+ `.import`)
- Create: `game/look/vfx/textures/lava_crust_noise.png` (+ `.import`)
- Create: `game/look/vfx/textures/oil_ripple_noise.png` (+ `.import`)

**Interfaces:**
- Consumes: `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (read-only tar.gz archive).
- Produces: 9 Godot-imported `<= 256×256` PNG textures under `res://game/look/vfx/textures/` (7 white-RGB + Alpha sprite masks, 2 seamless RGB grayscale noise maps).

- [ ] **Step 1: Generate labeled contact sheets in scratch directory and visually inspect candidates**

Run a one-off Python script (in `<appDataDir>/brain/<conversation-id>/scratch/extract_elemental_vfx.py`, using `BypassSandbox: true` only for reading the Unity package) that renders small labeled grid contact sheets from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` for:
- `Shapes/Fire*.png`, `Shapes/FlameMask.png` → pick cleanest painterly flame tongue (`flame_tongue.png`)
- `Shapes/FireEmbers*.png`, `Shapes/Sparks4.png`, `Shapes/Flare*.png` → pick crisp glowing spark/ember (`ember_spark.png`)
- `Shapes/LightingShape.png`, `Shapes/ElectricMask.png`, `Shapes/ZapsAtlas.png`, `Trails/TrailElectric*.png` → pick single crisp jagged electric zap (`electric_zap.png`; crop a single clean cell if using `ZapsAtlas.png`)
- `Shapes/SnowFlake.png`, `Shapes/SnowFlake2.png` → pick crisp stylized snowflake (`snowflake_crystal.png`)
- `Shapes/Drop.png`, `Shapes/Splash*.png` → pick organic viscous droplet/bubble splash (`oil_droplet.png`)
- `Shapes/FuzzyBall.png`, `Shapes/Glitter.png`, `Shapes/Glow*.png` → pick soft organic spore/mote (`briar_spore.png`)
- `Trails/SmokeTrail*.png`, `Trails/ToonDust*.png` → pick soft directional steam streak (`steam_streak.png`)
- `Noise/Noise*.png`, `Noise/SmokeNoise.png` → pick one cracked/cellular seamless noise (`lava_crust_noise.png`) and one smooth swirling seamless noise (`oil_ripple_noise.png`)

Inspect the contact sheets with `read_file` to confirm every pick is painterly, clean, and free of hard geometric/digital artifacts.

- [ ] **Step 2: Extract, downscale (`<= 256×256`), and normalize all 9 PNGs into `game/look/vfx/textures/`**

For the 7 sprite textures (`flame_tongue`, `ember_spark`, `electric_zap`, `snowflake_crystal`, `oil_droplet`, `briar_spore`, `steam_streak`): compute mask opacity from `alpha` (or luminance `L` if the source PNG is opaque white-on-black), write pure white RGB `(255, 255, 255)` with mask in Alpha (`RGBA`), and downscale with `Image.LANCZOS` to `<= 256×256` (keeping aspect ratio for streaks like `steam_streak.png`). For the 2 noise maps (`lava_crust_noise`, `oil_ripple_noise`): save as seamless `256×256` `RGB` grayscale PNGs.

- [ ] **Step 3: Import textures in Godot headless so `.import` sidecars are generated cleanly**

Run: `godot --headless --path . --import --quit`
Verify all 9 `.png` and `.png.import` files exist in `game/look/vfx/textures/`.

- [ ] **Step 4: Commit extracted textures**

```bash
git add game/look/vfx/textures
git commit -m "assets(vfx): extract 9 curated elemental VFX textures from All In 1 Vfx Toolkit"
```

---

### Task 2: Build the Three Elemental Shaders

**Files:**
- Create: `game/look/vfx/shaders/elemental_sprite_add.gdshader`
- Create: `game/look/vfx/shaders/elemental_sprite_mix.gdshader`
- Create: `game/look/vfx/shaders/elemental_surface.gdshader`

**Interfaces:**
- Consumes: `res://game/look/atmosphere/atmosphere_fog.gdshaderinc`, `game/look/atmosphere/textures/smoke_curl_normal.png`, `game/look/vfx/textures/*.png`.
- Produces:
  - `elemental_sprite_add.gdshader` uniforms: `sprite_tex`, `noise_tex`, `tint_color`, `emissive_gain`, `opacity`, `velocity_align`, `swap_uv`, `streak_aspect`, `rotate_by_phase`, `spin_speed`, `noise_scale`, `scroll_speed`, `erode_strength`, `erode_softness`, `soft_fade_dist`, `near_fade_start`, `near_fade_end`, `flood_y`.
  - `elemental_sprite_mix.gdshader` uniforms: same as above plus `daylight_scale` (default `1.0`), `daylight_tint` (default `vec3(1.0)`), `fog_strength` (default `1.0`).
  - `elemental_surface.gdshader` uniforms: `mode` (`0` = lava, `1` = oil), `noise_tex`, `curl_tex`, `freeze_mix` (`0.0..1.0`), `flow_speed`, `noise_scale`, `emissive_gain`.

- [ ] **Step 1: Create `game/look/vfx/shaders/elemental_sprite_add.gdshader`**

Implement `shader_type spatial; render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled;` including `atmosphere_fog.gdshaderinc`:
- Vertex shader:
  - Extracts particle center `MODEL_MATRIX[3].xyz` and scales `sx = length(MODEL_MATRIX[0].xyz)`, `sy = length(MODEL_MATRIX[1].xyz)`.
  - Reads `v_phase = INSTANCE_CUSTOM.x`, `v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0)`.
  - When `velocity_align < 0.5`: standard camera-facing billboard rotated by `v_phase * rotate_by_phase + TIME * spin_speed`.
  - When `velocity_align >= 0.5`: axial billboard using `vec3 axis = normalize(MODEL_MATRIX[1].xyz)` (populated by `ParticleProcessMaterial.particle_flag_align_y = true`), `right = normalize(cross(axis, to_cam))` with safe fallback, scaling width by `sx` and length by `sy * streak_aspect`.
- Fragment shader:
  - Discards below `flood_y`.
  - Samples `sprite_tex` (swapping UV when `swap_uv > 0.5`).
  - Optional scrolling `noise_tex` erosion driven by `v_age * erode_strength` with `smoothstep(erode, erode + erode_softness, mask * noise)`.
  - Applies reverse-Z `hint_depth_texture` soft-fade (`soft_fade_dist`) and near-camera fade (`near_fade_start`..`near_fade_end`).
  - Evaluates `atmo_eval_fog(v_world_pos, CAMERA_POSITION_WORLD)` and outputs `ALBEDO = tint_color * COLOR.rgb * emissive_gain * (1.0 - fog_eval.a)` and `ALPHA = clamp(alpha, 0.0, 1.0)`.

- [ ] **Step 2: Create `game/look/vfx/shaders/elemental_sprite_mix.gdshader`**

Same vertex/erosion/soft-fade/near-fade/`flood_y` structure as `elemental_sprite_add.gdshader`, with `render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;`:
- Multiplies `tint_color * COLOR.rgb * daylight_tint * daylight_scale * emissive_gain`.
- Blends fog with `mix(col, fog_eval.rgb, fog_eval.a * clamp(fog_strength, 0.0, 1.0))` (ramping fog_k smoothly toward `1.0` in dense Fog Night `smoothstep(0.70, 0.95, fog_eval.a)` matching `soft_mist.gdshader`).

- [ ] **Step 3: Create `game/look/vfx/shaders/elemental_surface.gdshader`**

Implement opaque `shader_type spatial; render_mode cull_back;` (**no** `ALPHA`, **no** `atmo_apply_fog()`, **no** `fog_disabled`):
- Passes world XZ position (`v_world_xz`) for seamless tiling independent of disc rotation.
- Always outputs `ROUGHNESS = 0.40; METALLIC = 0.0; SPECULAR = 0.0;` (strictly `< 0.5` for `cel_outline.glsl` and `<= 0.80` for `leaf_seed.glsl`).
- When `mode < 0.5` (Lava): dual-scrolling `noise_tex` (`lava_crust_noise.png`) warped by `curl_tex` (`smoke_curl_normal.png`) plus subtle radial edge darkening; dark basalt crust `ALBEDO` (`vec3(0.11, 0.08, 0.08)`) cracked open by boiling HDR molten orange-gold veins in `EMISSION` (`mix(vec3(0.95, 0.22, 0.03), vec3(1.0, 0.72, 0.16), hot) * emissive_gain`).
- When `mode >= 0.5` (Oil): pitch-dark viscous `ALBEDO` (`vec3(0.035, 0.038, 0.048)`) with view-dependent Fresnel + curl-warped `oil_ripple_noise.png` subtle petroleum iridescence (faint teal/violet/amber sheen in `EMISSION * 0.28`), smoothly crossfading via `freeze_mix` (`0.0..1.0`) into matte frosted ice-tar `ALBEDO = vec3(0.58, 0.72, 0.82)` with `EMISSION = vec3(0.0)`.

- [ ] **Step 4: Commit shaders**

```bash
git add game/look/vfx/shaders
git commit -m "feat(vfx): add fog-aware elemental sprite and opaque lava/oil surface shaders"
```

---

### Task 3: Build `ElectricArcRig`, `ElementalVfx` Factory, and Wire `AtmosphereDirector` + `ToyProp.encased`

**Files:**
- Create: `game/look/vfx/electric_arc_rig.gd`
- Create: `game/look/vfx/elemental_vfx.gd`
- Modify: `game/look/atmosphere/atmosphere_director.gd:568-580,658-680`
- Modify: `game/world/toys/toy_prop.gd:55-62,250-305,365-385`

**Interfaces:**
- Consumes: Task 1 textures, Task 2 shaders, `game/look/atmosphere/shaders/soft_mist.gdshader`, `game/look/atmosphere/shaders/lightning_bolt.gdshader`, `game/look/atmosphere/textures/*`.
- Produces:
  - `class_name ElectricArcRig extends Node3D`:
    - `enum Mode { PYLON, GRATE, LOCAL_TERMINAL }`
    - `var active := true` (setter shows/hides pooled arcs and pauses `_process`)
    - `var sputter_ratio := 0.0` (`0.0` = normal, `> 0.0` = shorter/slower sputter warning)
    - `func configure(p_mode: int, p_scale := 1.0, p_pool_size := 3) -> void`
  - `class_name ElementalVfx extends RefCounted`:
    - `static func update_atmosphere(state: AtmosphereState) -> void`
    - `static func reset_atmosphere_defaults() -> void`
    - `static func make_surface_material(mode: int) -> ShaderMaterial` (fresh per-instance material sharing cached shader & textures)
    - `static func set_emitters(emitters: Array, on: bool) -> void`
    - `static func set_emitters_rate(emitters: Array, speed_mul: float, amount_ratio := 1.0) -> void`
    - `static func attach_fire_cluster(parent: Node3D, cfg := {}) -> Dictionary`
    - `static func attach_electric_cluster(parent: Node3D, cfg := {}) -> Dictionary`
    - `static func attach_cryo_plume(parent: Node3D, cfg := {}) -> Dictionary`
    - `static func attach_cryo_ambient(parent: Node3D, cfg := {}) -> Dictionary`
    - `static func attach_steam_jet(parent: Node3D, cfg := {}) -> Dictionary`
    - `static func attach_oil_seep_vfx(parent: Node3D, cfg := {}) -> Dictionary`
    - `static func attach_oil_drum_vfx(parent: Node3D, cfg := {}) -> Dictionary`
    - `static func attach_pressure_tank_vfx(parent: Node3D, cfg := {}) -> Dictionary`
    - `static func attach_fuel_crate_vfx(parent: Node3D) -> Dictionary`
    - `static func attach_thorn_vines_vfx(parent: Node3D) -> Dictionary`
    - `static func attach_wind_fan_vfx(parent: Node3D, origin: Vector3) -> Dictionary`

- [ ] **Step 1: Create `game/look/vfx/electric_arc_rig.gd`**

Implement `class_name ElectricArcRig extends Node3D` reusing `lightning_bolt.gdshader` and `lightning_trail.png` with electric cyan-white HDR core (`Vector3(2.2, 2.75, 3.0)`) and cyan corona (`Color(0.16, 0.86, 1.0)`):
- Pre-allocates `pool_size` (2–4) local-space `MeshInstance3D` ribbon slots on `configure()` (zero per-frame node creation/deletion churn; `cast_shadow = SHADOW_CASTING_SETTING_OFF`, `visibility_range_end = 55.0`).
- Each slot tracks `{mesh_inst, mat, age, life, cooldown, phase}` and rebuilds its jagged ribbon `ArrayMesh` (using the same camera-billboarded strip format as `LightningBolt._append_ribbon`) when `cooldown` expires:
  - `Mode.PYLON`: alternates between internal arcs (crown `(0, 2.12, 0)` ↔ coil rings at `y = 0.90..1.82`, `r = 0.42`) and outward whipping tendrils reaching `1.8..3.3 m` radially from the pylon at heights `0.15..2.2 m` (organically conveying the `3.5 m` shock reach).
  - `Mode.GRATE`: horizontal/diagonal arcs jumping across vertical bar X positions (`[-1.35, 1.35]`) and height `y ∈ [0.25, 2.35]` plus top coil jumps.
  - `Mode.LOCAL_TERMINAL`: short crisp arcs (`0.28..0.55 m * scale`) snapping across top terminals or skimming the pad surface.
- Respects `active` (hiding all slots immediately when false) and `sputter_ratio` (slowing cadence and shortening arc length for grate re-energize warning).

- [ ] **Step 2: Create `game/look/vfx/elemental_vfx.gd`**

Implement `class_name ElementalVfx extends RefCounted` with static caches (`_mats`, `_curves`, `_ramps`, `_mist_presets`, `_mix_presets`) and all 11 composable builders + `update_atmosphere(state)` / `reset_atmosphere_defaults()`:
- Cache shared `ShaderMaterial` presets by key (`&"fire_flame"`, `&"fire_ember"`, `&"fire_soot"`, `&"electric_zap"`, `&"cryo_mist"`, `&"cryo_crystal"`, `&"steam_plume"`, `&"steam_streak"`, `&"oil_fume"`, `&"oil_bubble"`, `&"water_drop"`, `&"water_mist"`, `&"briar_spore"`, `&"wind_streak"`).
- Track non-emissive `soft_mist` and `elemental_sprite_mix` cached materials alongside their daytime base colors so `ElementalVfx.update_atmosphere(state)` scales their colors cleanly for dusk/night (with a `0.42` readability floor on cryo/steam/wind/water so silent hazards stay legible in Moonlit/Blizzard Night) and pushes `flood_y = state.flood_level - 0.1`.
- `make_surface_material(mode: int)` creates a fresh `ShaderMaterial` referencing `elemental_surface.gdshader` + cached `lava_crust_noise.png` / `oil_ripple_noise.png` / `smoke_curl_normal.png` (so `OilSeepHazard`'s `freeze_mix` is isolated per instance).
- Every `GPUParticles3D` built sets explicit `visibility_aabb`, `cast_shadow = SHADOW_CASTING_SETTING_OFF`, `visibility_range_end = 55.0`, and `local_coords = false` for drifting plumes/embers/wind streaks (and `local_coords = true` only for tight surface-locked sparks if appropriate).

- [ ] **Step 3: Wire `ElementalVfx.update_atmosphere(state)` in `game/look/atmosphere/atmosphere_director.gd`**

- In `_update_frame()` right after `poi_atmosphere.update_state(state)`: call `ElementalVfx.update_atmosphere(state)`.
- In `_apply_flat_room_defaults()`: call `ElementalVfx.reset_atmosphere_defaults()`.

- [ ] **Step 4: Gate `ToyProp` VFX on `encased` in `game/world/toys/toy_prop.gd`**

- In `var encased := false` setter: when `encased != v`, update `encased = v`; if `is_inside_tree()`, set `freeze = true` when `encased` and call `_apply_mode()` so VFX suppress immediately on encasing and wake immediately when unencased!
- In `probe_encased()`: setting `encased = false` triggers the setter (which calls `_apply_mode()` and `_update_terrain_ready()`).
- In `_apply_mode()`: add helper `func is_vfx_live() -> bool: return not proxy_mode and not depleted and not encased` and set `vfx_root.visible = is_vfx_live()`.

- [ ] **Step 5: Commit shared VFX kit and core hooks**

```bash
git add game/look/vfx/electric_arc_rig.gd game/look/vfx/elemental_vfx.gd game/look/atmosphere/atmosphere_director.gd game/world/toys/toy_prop.gd
git commit -m "feat(vfx): add ElementalVfx factory, ElectricArcRig, atmosphere hook, and encased gating"
```

---

### Task 4: Wire Fire / Magma & Thorn Vines VFX (`LavaPool`, `BlazingBrazier`, `Campfire`, `ShipBoiler`, `ThornVines`)

**Files:**
- Modify: `game/world/hazards/lava_pool_hazard.gd`
- Modify: `game/world/toys/blazing_brazier.gd`
- Modify: `game/world/toys/blazing_brazier.tscn`
- Modify: `game/world/toys/campfire_toy.tscn`
- Modify: `game/world/toys/ship_boiler_toy.tscn`
- Modify: `game/world/hazards/thorn_vines_hazard.gd`

**Interfaces:**
- Consumes: `ElementalVfx.make_surface_material(0)`, `ElementalVfx.attach_fire_cluster()`, `ElementalVfx.attach_thorn_vines_vfx()`, `ElementalVfx.set_emitters()`, `ElementalVfx.set_emitters_rate()`, `ToyProp.is_vfx_live()`.
- Produces: Textured animated lava surface + fire/ember/soot VFX on `LavaPoolHazard`; unified textured flame/ember/soot VFX on `BlazingBrazier`, `CampfireToy`, `ShipBoilerToy` responding to `lit`, squall sputter, and `_oil_fuse_left`; idle spores + burn flames + brittle frost VFX on `ThornVinesHazard`.

- [ ] **Step 1: Upgrade `game/world/hazards/lava_pool_hazard.gd`**

- In `_build_visuals()`: replace `lava_mat` `StandardMaterial3D` on `core` with `ElementalVfx.make_surface_material(0)`.
- Override `_apply_mode()`: call `super._apply_mode()`; lazily build `_vfx = ElementalVfx.attach_fire_cluster(vfx_root, {"origin": Vector3(0.0, 0.24, 0.0), "radius": 1.35, "scale": 1.45, "soot_scale": 1.2, "flame_amount": 22, "ember_amount": 22, "soot_amount": 12})` on first live activation (`not proxy_mode and not cleared_flag`); toggle `ElementalVfx.set_emitters(_vfx.emitters, not proxy_mode and not cleared_flag)`.
- In `_tick_live(dt)`: add subtle warm organic flicker to `_glow_light.light_energy` (`2.3..2.9`).

- [ ] **Step 2: Upgrade `game/world/toys/blazing_brazier.gd` and clean `.tscn` scenes**

- In `blazing_brazier.tscn`, `campfire_toy.tscn`, and `ship_boiler_toy.tscn`: remove the inline untextured `Embers` `GPUParticles3D` node and its `ember_process`/`ember_mat`/`ember_quad` sub-resources (keep `Vfx` and `Vfx/FlameLight`). Add exported `vfx_scale` / `soot_scale` overrides (`CampfireToy`: `vfx_scale = 1.15, soot_scale = 1.1`; `ShipBoilerToy`: `vfx_scale = 1.25, soot_scale = 1.65`).
- In `blazing_brazier.gd`:
  - Add `@export var vfx_scale := 1.0` and `@export var soot_scale := 1.0`.
  - Lazily build `_fire_vfx = ElementalVfx.attach_fire_cluster(vfx_root, {"origin": Vector3(0.0, heat_origin_y, 0.0), "radius": 0.30 * vfx_scale, "scale": vfx_scale, "soot_scale": soot_scale})` on first `is_vfx_live()` inside `_apply_mode()`.
  - Update `_apply_lit_visuals()` and `_tick_live(dt)` oil-fuse branch to drive `_fire_vfx.emitters` (`emitting = show`, squall sputter scaling `speed_scale` & `amount_ratio`, oil fuse ramping `speed_scale` & `FlameLight` flare, plus gentle live light flicker).

- [ ] **Step 3: Upgrade `game/world/hazards/thorn_vines_hazard.gd`**

- Add `_vfx_aligned: Node3D` under `vfx_root`, oriented in `_apply_surface_alignment()` to match `_aligned_root.transform = Transform3D(align, Vector3.ZERO)`.
- Lazily build `_vfx = ElementalVfx.attach_thorn_vines_vfx(_vfx_aligned)` on first live `_apply_mode()`, syncing `_sync_vfx_state()`:
  - Default live: `spores` on, `burn_emitters` off, `brittle_emitters` off.
  - `ignited == true`: `spores` off, `burn_emitters` on.
  - `brittle == true`: `spores` off, `brittle_emitters` on.
  - `proxy_mode` or `cleared_flag`: all emitters off.

- [ ] **Step 4: Commit Fire & Thorn Vines VFX**

```bash
git add game/world/hazards/lava_pool_hazard.gd game/world/toys/blazing_brazier.gd game/world/toys/blazing_brazier.tscn game/world/toys/campfire_toy.tscn game/world/toys/ship_boiler_toy.tscn game/world/hazards/thorn_vines_hazard.gd
git commit -m "feat(vfx): add textured fire, lava surface, and thorn vine VFX"
```

---

### Task 5: Wire Electric / Charge VFX (`ArcPylon`, `ElectrifiedGrate`, `SparkBox`, `HeavyBattery`, `RubberBumper`)

**Files:**
- Modify: `game/world/hazards/arc_pylon_hazard.gd`
- Modify: `game/world/hazards/electrified_grate_hazard.gd`
- Modify: `game/world/toys/spark_box_toy.gd`
- Modify: `game/world/toys/spark_box_toy.tscn`
- Modify: `game/world/toys/heavy_battery_toy.tscn`
- Modify: `game/world/toys/rubber_bumper_toy.gd`
- Modify: `game/world/toys/rubber_bumper_toy.tscn`

**Interfaces:**
- Consumes: `ElementalVfx.attach_electric_cluster()`, `ElectricArcRig.Mode`, `ElementalVfx.set_emitters()`, `ToyProp.is_vfx_live()`.
- Produces: Textured cyan zap sprites + procedural jagged `ElectricArcRig` ribbons across all 5 electric hazards and toys, respecting `discharge_timer` (with 1.0 s sputter warning) on `ElectrifiedGrateHazard`, `is_charged()` on `RubberBumperToy`, and `proxy_mode`/`encased`.

- [ ] **Step 1: Upgrade `game/world/hazards/arc_pylon_hazard.gd`**

- Override `_apply_mode()`: lazily build `_elec_vfx = ElementalVfx.attach_electric_cluster(vfx_root, {"mode": ElectricArcRig.Mode.PYLON, "origin": Vector3(0.0, PYLON_HEIGHT - 0.35, 0.0), "scale": 1.0, "spark_radius": 0.65, "spark_amount": 20, "add_light": false})` on first live activation; sync `arc_rig.active` and `sparks.emitting` to `not proxy_mode and not cleared_flag`.
- Subtle `_arc_light` pulse in `_tick_live(dt)`.

- [ ] **Step 2: Upgrade `game/world/hazards/electrified_grate_hazard.gd`**

- In `_apply_mode()`: lazily build `_elec_vfx = ElementalVfx.attach_electric_cluster(vfx_root, {"mode": ElectricArcRig.Mode.GRATE, "origin": Vector3(0.0, FRAME_H * 0.5, 0.0), "scale": 1.0, "box_extents": Vector3(FRAME_W * 0.46, FRAME_H * 0.42, 0.10), "spark_amount": 22, "add_light": false})` on first live activation.
- In `_update_charge_visuals()` and `_tick_live(dt)`:
  - Live (`discharge_timer <= 0.0`): `arc_rig.active = true`, `arc_rig.sputter_ratio = 0.0`, `sparks.emitting = true`, `sparks.amount_ratio = 1.0`.
  - Discharged (`discharge_timer > 1.0`): `arc_rig.active = false`, `sparks.emitting = false`.
  - Re-energizing warning (`0.0 < discharge_timer <= 1.0`): `arc_rig.active = true`, `arc_rig.sputter_ratio = clampf(discharge_timer, 0.15, 1.0)`, `sparks.emitting = true`, `sparks.amount_ratio = 0.35`.

- [ ] **Step 3: Upgrade `game/world/toys/spark_box_toy.gd` and clean `.tscn` scenes**

- In `spark_box_toy.tscn` and `heavy_battery_toy.tscn`: remove inline untextured `ElectricArc` `GPUParticles3D` and `arc_process`/`arc_mat`/`arc_quad` sub-resources (keep `Vfx`); add `vfx_scale = 1.3` on `heavy_battery_toy.tscn`.
- In `spark_box_toy.gd`: add `@export var vfx_scale := 1.0`; lazily build `_elec_vfx = ElementalVfx.attach_electric_cluster(vfx_root, {"mode": ElectricArcRig.Mode.LOCAL_TERMINAL, "origin": Vector3(0.0, terminal_origin_y + 0.14, 0.0), "scale": vfx_scale, "spark_radius": 0.28 * vfx_scale, "spark_amount": 16, "add_light": true, "light_range": 3.5 * vfx_scale})` on first `is_vfx_live()` in `_apply_mode()`, syncing active state cleanly on proxy/encased/deplete.

- [ ] **Step 4: Upgrade `game/world/toys/rubber_bumper_toy.gd` and clean `rubber_bumper_toy.tscn`**

- In `rubber_bumper_toy.tscn`: remove inline untextured `ChargedSparks` `GPUParticles3D` and sub-resources (keep `Vfx`).
- In `rubber_bumper_toy.gd`: lazily build `_elec_vfx = ElementalVfx.attach_electric_cluster(vfx_root, {"mode": ElectricArcRig.Mode.LOCAL_TERMINAL, "origin": Vector3(0.0, 0.28, 0.0), "scale": 1.15, "spark_radius": 0.52, "spark_amount": 18, "add_light": false, "pool_size": 2})` on first `is_vfx_live()` and toggle `arc_rig.active` + `sparks.emitting` strictly via `is_charged()`.

- [ ] **Step 5: Commit Electric / Charge VFX**

```bash
git add game/world/hazards/arc_pylon_hazard.gd game/world/hazards/electrified_grate_hazard.gd game/world/toys/spark_box_toy.gd game/world/toys/spark_box_toy.tscn game/world/toys/heavy_battery_toy.tscn game/world/toys/rubber_bumper_toy.gd game/world/toys/rubber_bumper_toy.tscn
git commit -m "feat(vfx): add crackling electric arcs and textured zap VFX to all charge props"
```

---

### Task 6: Wire Frost / Cryo & Steam VFX (`CryoVent`, `CryoTank`, `IceCore`, `SteamLeak`)

**Files:**
- Modify: `game/world/hazards/cryo_vent_hazard.gd`
- Modify: `game/world/toys/cryo_tank_toy.gd`
- Modify: `game/world/toys/cryo_tank_toy.tscn`
- Modify: `game/world/toys/ice_core_toy.tscn`
- Modify: `game/world/hazards/steam_leak_hazard.gd`

**Interfaces:**
- Consumes: `ElementalVfx.attach_cryo_plume()`, `ElementalVfx.attach_cryo_ambient()`, `ElementalVfx.attach_steam_jet()`, `ElementalVfx.set_emitters()`, `ToyProp.is_vfx_live()`.
- Produces: Textured billowing cryo mist + snowflake crystal streams on `CryoVentHazard` (replacing flat translucent cylinder), sinking frost mist + snowflakes on `CryoTankToy`/`IceCoreToy`, and high-pressure warm-white billowing steam + velocity-aligned streaks on `SteamLeakHazard` (replacing flat translucent cylinder).

- [ ] **Step 1: Upgrade `game/world/hazards/cryo_vent_hazard.gd`**

- In `_build_visuals()`: **remove** the untextured translucent `CylinderMesh` cone (`mist_mat` + `cone`) completely, keeping the surface-aligned `_plume = Node3D.new()` (`name = &"FrostPlume"`) under `vfx_root`.
- In `_apply_mode()`: lazily build `_cryo_vfx = ElementalVfx.attach_cryo_plume(_plume, {"origin": Vector3(0.0, 0.82, 0.0), "length": CONE_LENGTH, "end_radius": CONE_END_RADIUS})` on first live activation; sync `ElementalVfx.set_emitters(_cryo_vfx.emitters, not proxy_mode and not cleared_flag and not plugged)`.
- In `_tick_live(dt)`: keep `_plume.visible = true` while live and toggle `ElementalVfx.set_emitters(_cryo_vfx.emitters, not plugged)` so plugging lets existing mist dissipate smoothly.

- [ ] **Step 2: Upgrade `game/world/toys/cryo_tank_toy.gd` and clean `.tscn` scenes**

- In `cryo_tank_toy.tscn` and `ice_core_toy.tscn`: remove inline untextured `ColdMist` `GPUParticles3D` and sub-resources (keep `Vfx`); set `vfx_scale = 1.3` on `ice_core_toy.tscn`.
- In `cryo_tank_toy.gd`: add `@export var vfx_scale := 1.0`; lazily build `_cryo_vfx = ElementalVfx.attach_cryo_ambient(vfx_root, {"origin": Vector3(0.0, 0.60, 0.0), "scale": vfx_scale})` on first `is_vfx_live()` in `_apply_mode()`, and drive `ElementalVfx.set_emitters(_cryo_vfx.emitters, is_active_cooling() and not encased)` in `_apply_mode()` and `_tick_live(dt)`.

- [ ] **Step 3: Upgrade `game/world/hazards/steam_leak_hazard.gd`**

- In `_build_visuals()`: **remove** the untextured translucent `CylinderMesh` cone (`core_mat` + `core_cone`) completely, keeping the surface-aligned `_jet = Node3D.new()` (`name = &"SteamJet"`) under `vfx_root`.
- In `_apply_mode()`: lazily build `_steam_vfx = ElementalVfx.attach_steam_jet(_jet, {"origin": Vector3(0.0, 0.76, 0.0), "length": JET_LENGTH, "outer_radius": OUTER_RADIUS})` on first live activation; sync `ElementalVfx.set_emitters(_steam_vfx.emitters, not proxy_mode and not cleared_flag and not plugged)`.
- In `_tick_live(dt)`: toggle `ElementalVfx.set_emitters(_steam_vfx.emitters, not plugged)` cleanly.

- [ ] **Step 4: Commit Frost & Steam VFX**

```bash
git add game/world/hazards/cryo_vent_hazard.gd game/world/toys/cryo_tank_toy.gd game/world/toys/cryo_tank_toy.tscn game/world/toys/ice_core_toy.tscn game/world/hazards/steam_leak_hazard.gd
git commit -m "feat(vfx): replace flat cryo/steam cones and square mist quads with textured plumes"
```

---

### Task 7: Wire Oil / Volatile Fuel & Wind VFX (`OilSeep`, `FuelDrum`, `PressureTank`, `SuspendedLoad` Fuel Crate, `WindFan`)

**Files:**
- Modify: `game/world/hazards/oil_seep_hazard.gd`
- Modify: `game/world/toys/fuel_drum_toy.gd`
- Modify: `game/world/toys/fuel_drum_toy.tscn`
- Modify: `game/world/toys/pressure_tank_toy.gd`
- Modify: `game/world/hazards/suspended_load_hazard.gd`
- Modify: `game/world/toys/wind_fan_toy.gd`

**Interfaces:**
- Consumes: `ElementalVfx.make_surface_material(1)`, `ElementalVfx.attach_oil_seep_vfx()`, `ElementalVfx.attach_oil_drum_vfx()`, `ElementalVfx.attach_pressure_tank_vfx()`, `ElementalVfx.attach_fuel_crate_vfx()`, `ElementalVfx.attach_wind_fan_vfx()`, `ElementalVfx.set_emitters()`, `ElementalVfx.set_emitters_rate()`, `ToyProp.is_vfx_live()`.
- Produces: Animated iridescent oil surface + fumes/bubbles/frost-inert swap on `OilSeepHazard`; textured oil vapor + fuse spark/flame flare on `FuelDrumToy`; volatile valve hiss/warning sparks vs frosted cryo mist on `PressureTankToy`; fuel-crate fumes on fuel `SuspendedLoadHazard`; directional 12 m wind-streak cone + dynamic 5-element carry stream on `WindFanToy`.

- [ ] **Step 1: Upgrade `game/world/hazards/oil_seep_hazard.gd`**

- In `_build_visuals()`: replace `slick_mat` `StandardMaterial3D` on `_slick_mesh` with a per-instance `_slick_mat = ElementalVfx.make_surface_material(1)`.
- Override `_apply_mode()`: lazily build `_oil_vfx = ElementalVfx.attach_oil_seep_vfx(vfx_root, {"radius": BASIN_RADIUS - 0.15})` on first live activation; call `_sync_vfx_state()`.
- In `_freeze_inert()`: set `_slick_mat.set_shader_parameter(&"freeze_mix", 1.0)` and call `_sync_vfx_state()` (oil fumes & bubbles off, quiet frosted rime mist on).

- [ ] **Step 2: Upgrade `game/world/toys/fuel_drum_toy.gd` and clean `fuel_drum_toy.tscn`**

- In `fuel_drum_toy.tscn`: remove inline untextured `OilVapor` & `FuseSparks` `GPUParticles3D` and sub-resources (keep `Vfx`).
- In `fuel_drum_toy.gd`: lazily build `_drum_vfx = ElementalVfx.attach_oil_drum_vfx(vfx_root)` on first `is_vfx_live()` in `_apply_mode()`, wiring `vapor.emitting = is_vfx_live()` and `fuse_emitters` + `fuse_light` to `_fusing` (ramping intensity/light energy during `_tick_live(dt)` and stopping cleanly in `_defuse()`).

- [ ] **Step 3: Upgrade `game/world/toys/pressure_tank_toy.gd`**

- Lazily build `_tank_vfx = ElementalVfx.attach_pressure_tank_vfx(vfx_root)` on first `is_vfx_live()` in `_apply_mode()`.
- In `_update_visual_state()`:
  - When `not is_vfx_live()`: all emitters off, `valve_light.visible = false`.
  - When `frosted_timer > 0.0`: `unstable_emitters` off, `valve_light.visible = false`, `frost_emitters` on with `amount_ratio = clampf(frosted_timer / 3.0, 0.25, 1.0)` so stabilization visibly wears off in the final 3 s.
  - When `frosted_timer <= 0.0`: `frost_emitters` off, `unstable_emitters` on, `valve_light.visible = true` pulsing in sync with the warning band.

- [ ] **Step 4: Upgrade fuel crate variant in `game/world/hazards/suspended_load_hazard.gd`**

- In `_build_visuals()`: add a `Vfx` `Node3D` child to `_crate` (`_crate.vfx_root = c_vfx`) so `ToyProp._apply_mode()` manages its visibility naturally.
- In `LoadCrate` (or `SuspendedLoadHazard._apply_mode()`): when `is_fuel_variant == true` and live (`not proxy_mode and not cleared_flag`), lazily build `_crate_vfx = ElementalVfx.attach_fuel_crate_vfx(_crate.vfx_root)` so murky fuel fumes & subtle warning sparks travel and fall with the red crate until detonation. Non-fuel steel crates build zero VFX.

- [ ] **Step 5: Upgrade `game/world/toys/wind_fan_toy.gd`**

- Lazily build `_wind_vfx = ElementalVfx.attach_wind_fan_vfx(vfx_root, Vector3(0.0, SHROUD_SIZE.y * 0.52, MOUTH_Z))` on first `is_vfx_live()` in `_apply_mode()`.
- Track `_carry_kind: StringName` (`&""`, `&"fire"`, `&"frost"`, `&"charge"`, `&"oil"`, `&"water"`) derived from the exact same priority order as `_update_carry_visual(loaded)`.
- Sync in `_apply_mode()`, `_update_carry_visual()`, and `_tick_live()`:
  - `airflow.emitting = blowing_live` (`wind_cone.blowing and is_vfx_live()`).
  - Activate only the carry emitters matching `_carry_kind` while `blowing_live`, turning all carry emitters off when held, proxied, encased, depleted, or when `_carry_timer` expires.

- [ ] **Step 6: Commit Oil, Volatile Fuel, and Wind VFX**

```bash
git add game/world/hazards/oil_seep_hazard.gd game/world/toys/fuel_drum_toy.gd game/world/toys/fuel_drum_toy.tscn game/world/toys/pressure_tank_toy.gd game/world/hazards/suspended_load_hazard.gd game/world/toys/wind_fan_toy.gd
git commit -m "feat(vfx): add oil sheen/fumes, volatile pressure tank, fuel crate, and wind fan VFX"
```

---

### Task 8: Write & Run Focused Verification Suite (`tests/verify_elemental_vfx.gd`) & Regression Checks

**Files:**
- Create: `tests/verify_elemental_vfx.gd`

**Interfaces:**
- Consumes: All 19 elemental hazards/toys, `ElementalVfx`, `ElectricArcRig`, `game/look/vfx/textures/*.png`, `game/look/vfx/shaders/*.gdshader`, `AtmosphereState`.
- Produces: Focused headless test verifying every spec invariant and all 5 Review Focus items, plus regression confirmation on existing hazard & toy tests.

- [ ] **Step 1: Create `tests/verify_elemental_vfx.gd`**

Write a `SceneTree` headless verification script inside `flat_room = true` asserting:
1. **Asset & shader contract (Review Focus #5):** All 9 PNGs under `game/look/vfx/textures/` load as valid `Texture2D` (`width <= 256`, `height <= 256`); `elemental_surface.gdshader` contains `ROUGHNESS = 0.40` and does NOT contain `ALPHA` or `atmo_apply_fog`; `elemental_sprite_add.gdshader` contains `blend_add` and `atmo_eval_fog`; `elemental_sprite_mix.gdshader` contains `blend_mix` and `atmo_eval_fog`.
2. **All 19 live elemental props have textured VFX & zero untextured quads / placeholder cones:** Instantiate every one of the 19 elemental hazards and toys live (`proxy_mode = false`); assert `Vfx` exists and contains at least one `GPUParticles3D` (or `ElectricArcRig`), assert **zero** `GPUParticles3D` draw passes use an untextured `StandardMaterial3D`, assert `CryoVentHazard` and `SteamLeakHazard` have zero `CylinderMesh` under `Vfx`, and assert non-fuel `SuspendedLoadHazard` steel crate has zero VFX emitters while fuel variant has active emitters.
3. **Proxy suppression & idempotency (Review Focus #4):** Instantiate proxies (`proxy_mode = true`) and assert `vfx_root.visible == false` and zero active emitters; call `_apply_mode()` twice on live props and assert VFX child counts do not grow; verify `mark_cleared()` / `_deplete()` disables emitters and `ElectricArcRig.active`.
4. **Encased toy gating (Review Focus #1):** Spawn encased toys (`WindFanToy`, `PressureTankToy`, `SparkBoxToy`, `CryoTankToy`, `FuelDrumToy`, `RubberBumperToy`) with `encased = true` and `proxy_mode = false`; assert `vfx_root.visible == false` and zero active emitters; flip `encased = false` and assert VFX build and begin emitting immediately (with `RubberBumperToy` activating on `charge()`).
5. **Per-instance `OilSeepHazard` `freeze_mix` isolation (Review Focus #2):** Spawn two live `OilSeepHazard` instances; freeze only the first with a Frost shot; assert seep #1 has `freeze_mix == 1.0`, oil emitters off, frost mist on, while seep #2 still has `freeze_mix == 0.0` and oil emitters on.
6. **Post-ready `setup()` alignment (Review Focus #3):** Add `CryoVentHazard`, `SteamLeakHazard`, and `ThornVinesHazard` to the tree first, then call `setup()` with horizontal `Vector3.RIGHT` normal; assert their aligned VFX root basis `+Y` matches `Vector3.RIGHT` (`dot > 0.99`).
7. **State transitions:** Verify `BlazingBrazier` `lit = false` -> emitters off & oil-shot fuse -> flare; `ElectrifiedGrateHazard` siphon -> `discharge_timer > 0` -> arcs/sparks off; `CryoVentHazard` & `SteamLeakHazard` plugged -> emitters off; `PressureTankToy` frost shot -> valve emitters off & frost emitters on; `ThornVinesHazard` frost -> brittle emitters on & fire -> burn emitters on; `RubberBumperToy` charge -> sparks & arcs on; `WindFanToy` hold -> emitters off, and shooting Fire/Frost/Charge/Oil/Water activates the corresponding carry emitter group; `ElementalVfx.update_atmosphere(state)` updates `flood_y` cleanly without errors.

- [ ] **Step 2: Run the focused VFX test and existing hazard/toy regression tests**

Run:
```bash
godot --headless --path . --script res://tests/verify_elemental_vfx.gd && \
godot --headless --path . --script res://tests/verify_hazards_and_chemistry.gd && \
godot --headless --path . --script res://tests/verify_toys_and_scatter.gd
```
Expected: All three exit with code 0 and zero failures. Fix any reported errors before re-running.

- [ ] **Step 3: Commit verification test**

```bash
git add tests/verify_elemental_vfx.gd
git commit -m "test(vfx): add focused verification for all 19 elemental toy and hazard VFX"
```
