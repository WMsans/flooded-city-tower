# Elemental Toy & Hazard VFX Design

**Date:** 2027-01-01  
**Status:** Approved  
**Scope:** All 19 elemental `WorldHazard` and `ToyProp` classes across Fire/Magma, Electric/Charge, Frost/Cryo, Steam, Oil/Volatile Fuel, Thorn Vines, and Wind.

---

## 1. Intent & Why

The newly implemented environmental hazards and physics toys (`LavaPoolHazard`, `ArcPylonHazard`, `ElectrifiedGrateHazard`, `CryoVentHazard`, `SteamLeakHazard`, `OilSeepHazard`, `ThornVinesHazard`, `WindFanToy`, `PressureTankToy`, and the fuel variant of `SuspendedLoadHazard`) currently have either **no VFX at all** (empty `Vfx` roots or a lone `OmniLight3D`) or **placeholder flat translucent cylinders**. Meanwhile, the earlier elemental toys (`BlazingBrazier`, `CampfireToy`, `ShipBoilerToy`, `SparkBoxToy`, `HeavyBatteryToy`, `CryoTankToy`, `IceCoreToy`, `FuelDrumToy`, `RubberBumperToy`) emit **untextured solid-color square quads**.

Because of this, players cannot tell at a glance what element a prop holds, where its hazard or flow reaches, or whether it is currently active, safe, or about to explode.

This design establishes a single, organic, BotW-inspired textured elemental VFX kit backed by curated sprites and noises from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` (plus the 13 textures already extracted into `game/look/atmosphere/textures/`), giving every elemental hazard and toy unmistakable visual identity and live state feedback.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **Instant elemental & danger readability:** Every elemental hazard and toy reads immediately as Fire, Electric, Frost, Steam, Oil/Volatile Fuel, Thorn Briar, or Wind from approach distance (up to `Loot.NEAR = 40 m`), with live VFX roughly matching its real danger or flow reach.
- **Purely organic / diegetic presentation (User-Decided):** Communicate element and reach through natural physical phenomena (flames, arcing bolts, billowing frost/steam plumes, oily fumes & sheen, wind streaks, spores/sparks) that fit the cel-shaded world and BotW-inspired atmosphere.
- **Unified visual language across all elemental props (User-Decided):** Upgrade both the newly implemented hazards/toys and the older square-quad `.tscn` toys onto the same shared textured VFX kit.
- **Clear state-transition feedback:** VFX dynamically reflect gameplay state changes (`lit`/squall sputter/oil fuse, `plugged`, `frosted_timer`, `discharge_timer`, `frozen_inert`, `ignited`/`brittle`, `is_charged()`, `is_active_cooling()`, and `WindFanToy`'s `wind_cone.carry`).
- **Seamless atmosphere & performance integration:** All new VFX integrate with the project's 3-band atmospheric fog (`atmosphere_fog.gdshaderinc`), soft depth fading, distant proxy suppression, and headless test execution.

### Non-Goals
- **Non-elemental physical obstacles:** `BrittleSlabHazard`, `HeavySteelCapToy`, `BalanceBeamHazard`, and the non-fuel steel crate variant of `SuspendedLoadHazard` are out of scope.
- **Gameplay or damage changes:** Zero changes to radii, DPS, cooldowns, siphon payloads, or chemistry rules.
- **Procedural noise generation:** No runtime `FastNoiseLite` / `NoiseTexture2D` VFX slop; all particle sprites and distortion maps come from authored PNGs in `All In 1 Vfx Toolkit v2.1.unitypackage`.

### Anti-Goals
- **Arcade ground decals or UI rings:** No glowing floor circles, warning outlines, or HUD-like overlays around hazard zones.
- **Unfogged neon sprites:** No `StandardMaterial3D` particles that stay harshly bright through dense Fog Night or clip sharply into voxel floors/ledges.
- **Untextured square quads or flat cones:** Zero flat solid-color `QuadMesh` particles and zero untextured translucent `CylinderMesh` plumes left anywhere on elemental toys or hazards.
- **Per-instance shader duplication or proxy bloat:** Never compile unique shaders per prop instance, and never run active GPU particle emitters or arc timers on distant (`proxy_mode = true`) proxies.

---

## 3. Constraints

1. **Atmospheric fog, day/night & cel compatibility:**
   - **Transparent particle shaders** (`elemental_sprite_add.gdshader`, `elemental_sprite_mix.gdshader`, reused `soft_mist.gdshader` and `lightning_bolt.gdshader`) must `#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"`:
     - `blend_mix` shaders blend `mix(col, fog_eval.rgb, fog_eval.a)`.
     - `blend_add` shaders attenuate `col *= (1.0 - fog_eval.a)` so additive fire/electricity fades naturally into Fog Night instead of adding fog color as bright rectangles.
   - **Opaque surface shader** (`elemental_surface.gdshader` — *our call*): renders in the standard opaque pass (`cull_back`, no `ALPHA` write, **no** `atmo_apply_fog()` call) so `CelEffect` and `AtmosphereEffect` (`PRE_TRANSPARENT`) apply cel shading, cloud shadows, and unified fog automatically with zero double-fogging, and the pool disc writes to `hint_depth_texture` so flames/fumes above it soft-fade cleanly. It must explicitly output `ROUGHNESS = 0.40` (`< 0.5` so `cel_outline.glsl` does not draw dark chroma-step outlines across internal lava veins or oil ripples, and strictly `<= 0.80` so `leaf_seed.glsl`'s `> 0.91` foliage pass never triggers) and `SPECULAR = 0.0`.
   - **Day/night tinting & flood clipping on non-emissive VFX (*our call*):** `AtmosphereDirector` calls `ElementalVfx.update_atmosphere(state)` once per frame when pushing atmosphere state, updating the small cached set of non-emissive `soft_mist` and `elemental_sprite_mix` materials with day/night ambient scaling (clamped to a `0.42` night readability floor on cryo/steam/wind so hazards stay readable in Moonlit/Blizzard Night without glowing neon white) and `flood_y = state.flood_level - 0.1` so sinking cryo/oil mist on floating toys clips cleanly at the flood plane. Emissive fire/lava/electric/spark presets remain bright HDR and only attenuate via fog.
2. **`_enforce_cel_materials` safety:** `ToyProp._enforce_cel_materials(visual_root)` duplicates any `StandardMaterial3D` under `Visual` and clamps roughness/metallic, leaving `ShaderMaterial` untouched. Putting `elemental_surface.gdshader` (`ShaderMaterial`) on `LavaPoolHazard`'s core disc and `OilSeepHazard`'s oil disc is automatically cel-safe and works in proxy mode too.
3. **Existing test contract:** `tests/verify_toys_and_scatter.gd` asserts `toy.get_node_or_null(^"Vfx") != null` on all `.tscn` toys. Every toy and hazard must preserve its `Vfx` child node (`vfx_root`).
4. **Headless testability:** `GPUParticles3D`, `ShaderMaterial`, and `MeshInstance3D` nodes must build cleanly under `--headless` (without touching `RenderingServer` compute/viewport APIs) so focused headless tests can verify VFX presence, texture bindings, proxy suppression, and state transitions.
5. **Lean texture budget & alpha hygiene:** Keep newly extracted textures in `game/look/vfx/textures/` lean (~8–11 PNGs, `<= 256×256`). Normalize sprite masks to pure white RGB `(255, 255, 255)` with shape opacity in the alpha channel (matching `game/look/atmosphere/textures/dust_mote.png`, `wind_wisp.png`, and `snow_soft.png`) so vertex/material tinting never produces dark edge fringes.
6. **3D orientation freedom:** `WindFanToy` is a carryable `RigidBody3D` that can point in any direction (or tumble mid-air); `CryoVentHazard`, `SteamLeakHazard`, and `ThornVinesHazard` align to arbitrary `surface_normal` vectors (floors, walls, ceilings). Directional streak shaders must orient along each particle's actual velocity axis (not a single shared world-space uniform).

---

## 4. Approaches Considered

### Option A — Shared Elemental VFX Kit (`ElementalVfx` factory + fog-aware shaders) *(Picked)*
- Reuse the 13 textures already in `game/look/atmosphere/textures/` and extract ~8–11 new curated sprites/noises from `All In 1 Vfx Toolkit v2.1.unitypackage` into `game/look/vfx/textures/`.
- Reuse `soft_mist.gdshader` and `lightning_bolt.gdshader`, and add three focused fog-aware shaders (`elemental_sprite_add.gdshader`, `elemental_sprite_mix.gdshader`, `elemental_surface.gdshader`).
- Provide a single `ElementalVfx` builder module + `ElectricArcRig` node that caches shared materials, meshes, curves, and gradients, attaching lightweight emitters under each prop's `vfx_root` on first live promotion (and replacing the untextured inline particles in the older `.tscn` toys).
- **Tradeoffs:** Small upfront module to build, but gives one consistent visual language, full 3-band fog + soft depth fading, minimal GPU memory via cached materials, effortless per-prop state hooks, and clean proxy/headless behavior.

### Option B — Standalone `.tscn` VFX Sub-Scenes with `StandardMaterial3D`
- Author individual `.tscn` particle scenes with Godot's built-in `StandardMaterial3D` billboards and instance them into each toy/hazard.
- **Tradeoffs:** Easy to tweak in the Godot Inspector, *but* `StandardMaterial3D` ignores `atmosphere_fog.gdshaderinc` and depth soft-fading (causing harsh floor clipping and bright silhouettes through heavy fog), and procedural electric arcs / dynamic `WindFan` carry swapping still require custom code.

### Option C — Global Batched MultiMesh Pool (like `PoiAtmosphere` / `VoxelFlames`)
- Register all live hazards/toys with a city-level manager that CPU-updates ~6 giant `MultiMeshInstance3D` pools every frame.
- **Tradeoffs:** Fewest draw calls at extreme counts, *but* heavy plumbing for moving/carried rigid bodies and per-prop state transitions for negligible gain—`WorldHazards` and `ToyProps` already cap live promotion to `Loot.NEAR` (40 m), keeping only a small handful of elemental props active around the player.

**Why Option A was picked:** It plugs directly into the project's existing cel/fog atmosphere pipeline, keeps every prop's state reactivity self-contained, and unifies all 19 elemental toys and hazards under one maintainable kit.

---

## 5. Architecture & Core Components

All new VFX code, shaders, and extracted textures live under `game/look/vfx/`:

```text
game/look/vfx/
├── elemental_vfx.gd                 # Shared cached factory & material/curve/gradient registry
├── electric_arc_rig.gd              # Procedural crackling lightning-ribbon spawner for electric props
├── shaders/
│   ├── elemental_sprite_add.gdshader  # Fog-attenuated additive billboard/velocity-aligned sprite shader
│   ├── elemental_sprite_mix.gdshader  # Fog-blended alpha billboard/velocity-aligned sprite shader
│   └── elemental_surface.gdshader     # Scrolling molten lava & iridescent oil/frosted-crust disc shader
└── textures/                        # Curated <=256x256 PNGs extracted from All In 1 Vfx Toolkit v2.1
```

### 5.1 Shaders

1. **`elemental_sprite_add.gdshader`** (`blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled`)
   - Used for glowing **fire tongues, embers, electric zap sprites, fuse sparks, pressure sparks, and burning flames**.
   - Supports two vertex modes via `uniform float velocity_align = 0.0`:
     - `0.0`: Camera-facing billboard preserving scale (`length(MODEL_MATRIX[0/1])`) and spin (`INSTANCE_CUSTOM.x * rotate_by_phase + TIME * spin_speed`).
     - `1.0`: Axial velocity-aligned billboard reading particle travel axis from `normalize(MODEL_MATRIX[1].xyz)` (populated automatically by `ParticleProcessMaterial.particle_flag_align_y = true`), crossed with camera vector so streaks orient cleanly at any 3D prop rotation using one shared material.
   - Samples `sprite_tex` alpha, optionally modulates/erodes with scrolling `noise_tex` (`erode_strength`, `scroll_speed`) driven by normalized particle age (`INSTANCE_CUSTOM.y`), applies soft depth fade (`soft_fade_dist`) and near-camera fade, multiplies HDR `emissive_gain` + particle `COLOR`, and attenuates cleanly by `(1.0 - fog_eval.a)`.

2. **`elemental_sprite_mix.gdshader`** (`blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled`)
   - Used for non-additive **snowflakes/ice glints, velocity-aligned wind wisps, steam inner pressure streaks, dark oil droplets/bubbles, water spray droplets, and thorn briar spores**.
   - Same dual vertex mode (`velocity_align = 0.0` or `1.0`), `sprite_tex` + optional erosion, depth soft fade, near-camera fade, and standard fog blend `mix(col, fog_eval.rgb, fog_eval.a)`.

3. **`elemental_surface.gdshader`** (`cull_back` — opaque spatial shader, *our call*)
   - Shared animated **opaque** surface shader for `LavaPoolHazard` (`mode = 0`, lava) and `OilSeepHazard` (`mode = 1`, oil). Because it is opaque, `AtmosphereEffect` handles fog automatically (do **not** call `atmo_apply_fog()`), `CelEffect` keeps it grounded in the world, `hint_depth_texture` works for soft particle fade above the pool, and explicit `ROUGHNESS = 0.40; SPECULAR = 0.0;` prevents both `leaf_seed.glsl` (`> 0.91`) and `cel_outline.glsl` internal hue lines (`>= 0.5`):
     - **Lava mode (`mode = 0`):** World-XZ/UV dual-scrolling `lava_crust_noise.png` warped by `smoke_curl_normal.png` creates drifting dark basalt-slag crust islands in `ALBEDO` over boiling HDR orange-gold molten veins driven via `EMISSION` (`emissive_gain`).
     - **Oil mode (`mode = 1`):** Pitch-dark viscous `ALBEDO` with slowly swirling subtle petroleum iridescence (faint teal/violet/amber sheen driven by view angle + warped `oil_ripple_noise.png`, tinted subtly via `EMISSION` so it reads clearly even under flat cel lighting) and slow surfacing ripple rings. A `uniform float freeze_mix = 0.0` (0..1) crossfades the surface into a matte frosted ice-tar crust (`Color(0.58, 0.72, 0.82)`, zero iridescent emission) when `OilSeepHazard.frozen_inert` becomes true.

4. **Reused existing shaders (unchanged):**
   - `game/look/atmosphere/shaders/soft_mist.gdshader` (`use_instance_custom = 0.0`) — billowing cryo mist, steam jet plume, boiler/fire soot wisps, dark oil fumes, frozen-inert rime mist, and wind dust puffs.
   - `game/look/atmosphere/shaders/lightning_bolt.gdshader` — used by `ElectricArcRig` for jagged HDR cyan-white crackling lightning ribbons.

### 5.2 `ElectricArcRig` (`game/look/vfx/electric_arc_rig.gd`)
A lightweight `Node3D` placed under `vfx_root` for electric hazards and toys (`ArcPylonHazard`, `ElectrifiedGrateHazard`, `SparkBoxToy`, `HeavyBatteryToy`, `RubberBumperToy`).
- Reuses `lightning_bolt.gdshader` + `lightning_trail.png` with electric cyan-white HDR palette (`core_color = vec3(2.2, 2.75, 3.0)`, `edge_color = Color(0.16, 0.86, 1.0)`), sharing one cached `ShaderMaterial` per rig (or a shared material with per-arc fade mesh updates).
- Runs a simple `_process(dt)` timer (only while `active == true` and `is_visible_in_tree()`) that maintains a small fixed pool (2–4) of local-space jagged ribbon `MeshInstance3D`s rebuilt in-place when each arc expires (zero repeated `queue_free()` / `add_child()` churn!).
- Supports three endpoint geometries:
  - **`PYLON` (`ArcPylonHazard`):** Mix of internal arcs (crown sphere ↔ coil rings) and outward whipping tendrils (crown/rings → random air/ground points at radius `1.8–3.3 m`, organically conveying the 3.5 m shock reach).
  - **`GRATE` (`ElectrifiedGrateHazard`):** Horizontal/diagonal arcs snapping between adjacent vertical bars and across the top insulator coils (`x ∈ [-1.35, 1.35]`, `y ∈ [0.25, 2.35]`).
  - **`LOCAL_TERMINAL` (`SparkBoxToy`, `HeavyBatteryToy`, `RubberBumperToy`):** Short crisp arcs (0.30–0.65 m) snapping across terminals or skimming the charged rubber pad surface.
- When `active = false` (e.g. `ElectrifiedGrateHazard` discharged, `RubberBumperToy` uncharged, or proxy mode), hides all arc meshes immediately and pauses timer work.
- Optional sputter mode (`sputter_ratio` 0..1) slows/shortens arcs during the final 1.0 s before `ElectrifiedGrateHazard` re-energizes.

### 5.3 `ElementalVfx` (`game/look/vfx/elemental_vfx.gd`)
Static factory + resource cache (keyed by preset `StringName`) that owns:
- Cached `ShaderMaterial` presets, `QuadMesh`es, `CurveTexture`s, and `GradientTexture1D`s (shared across all instances of the same element preset; per-emitter variations like radius, velocity, or `amount` live on lightweight `ParticleProcessMaterial` configs).
- High-level composable builders returning a small handle/Dictionary of created nodes (e.g. `{flames, embers, soot, light}`, `{mist, crystals}`, `{arcs, sparks, light}`, `{streaks, dust, carry_fx}`) so each hazard/toy script only wires 2–5 lines of state control instead of duplicating 80 lines of particle boilerplate.
- `ElementalVfx.update_atmosphere(state: AtmosphereState)` updates the cached non-emissive `soft_mist` and `elemental_sprite_mix` materials once per frame from `AtmosphereDirector` (day/night ambient scaling with a `0.42` readability floor + `flood_y = state.flood_level - 0.1` clipping).
- Helper `ElementalVfx.set_emitting(nodes, on: bool)` and `ElementalVfx.set_intensity(nodes, speed_mul, ratio)` for clean state transitions.

---

## 6. Texture Sourcing & Extraction Plan

### Reused Directly from `game/look/atmosphere/textures/` (Zero Duplication)
- `billow_noise_soft.png` — billowing cryo mist, steam plumes, oil fumes, boiler soot
- `wisp_noise_a.png` / `wisp_noise_b.png` — secondary wispy noise erosion
- `smoke_curl_normal.png` — UV curl warping for mist/steam & lava/oil surface flow
- `lightning_trail.png` — jagged ribbon texture for `ElectricArcRig`
- `wind_wisp.png` — velocity-aligned airflow streaks for `WindFanToy` & `SteamLeakHazard` inner jet
- `snow_soft.png` — soft falling frost mote fallback / secondary frost shimmer
- `dust_mote.png` — soft glowing spore / dust / ember glow base

### Newly Extracted from `/home/jeremy/Development/Unity/Packs/All In 1 Vfx Toolkit v2.1.unitypackage` → `game/look/vfx/textures/`
During implementation, the builder will generate labeled contact sheets for each candidate folder and visually inspect them to pick the cleanest painterly (non-digital, non-hard-geometric) sprite for each role, downscaled to `<= 256×256` PNG (white RGB + alpha mask for sprites; seamless RGB grayscale for noises):

| Target File (`game/look/vfx/textures/`) | Candidate Folder in Unity Package | Used By |
|---|---|---|
| `flame_tongue.png` | `Shapes/Fire1..21.png`, `Shapes/FlameMask.png` | `LavaPool`, `BlazingBrazier`, `Campfire`, `ShipBoiler`, `FuelDrum` fuse, `ThornVines` burn, `WindFan` fire carry |
| `ember_spark.png` | `Shapes/FireEmbers*.png`, `Shapes/Sparks4.png` | Fire embers, `FuelDrum` fuse sparks, `PressureTank` valve sparks, `SuspendedLoad` fuel sparks |
| `electric_zap.png` | `Shapes/LightingShape.png`, `Shapes/ElectricMask.png`, `Shapes/ZapsAtlas.png` (cropped single crisp zap) | `ArcPylon`, `ElectrifiedGrate`, `SparkBox`, `HeavyBattery`, `RubberBumper`, `WindFan` charge carry |
| `snowflake_crystal.png` | `Shapes/SnowFlake.png`, `Shapes/SnowFlake2.png` | `CryoVent`, `CryoTank`, `IceCore`, `PressureTank` frosted, `ThornVines` brittle, `WindFan` frost carry |
| `oil_droplet.png` | `Shapes/Drop.png`, `Shapes/Splash*.png` | `OilSeep` surface bubble pops, `WindFan` oil & water carry spray |
| `briar_spore.png` | `Shapes/Glitter.png`, `Shapes/FuzzyBall.png`, `Shapes/Glow*.png` | `ThornVines` idle crimson-violet danger spores |
| `steam_streak.png` | `Trails/SmokeTrail*.png`, `Trails/ToonDust*.png` | `SteamLeak` high-pressure inner hiss streaks (velocity-aligned) |
| `lava_crust_noise.png` | `Noise/Noise*.png` (cracked/cellular seamless noise) | `elemental_surface.gdshader` molten lava crust veins & boiling pattern |
| `oil_ripple_noise.png` | `Noise/Noise*.png` (smooth organic swirling noise) | `elemental_surface.gdshader` viscous iridescent oil sheen & frosted transition |

*(Exact 9 textures; builder may add at most 1–2 secondary sprite variants if contact-sheet inspection shows a clear readability win, staying under 12 new PNGs total.)*

---

## 7. Per-Prop Visual & State-Transition Specification (All 19 Props)

### A. Fire / Magma / Heat (5)

| Prop | Visual & VFX Composition (under `vfx_root`, plus surface shader where noted) | Live State Transitions |
|---|---|---|
| **`LavaPoolHazard`** (`lava_pool_hazard.gd`) | • **Surface (`Visual`):** `elemental_surface.gdshader` (lava mode) on the `1.6 m` core disc—drifting dark basalt crust over boiling HDR orange-gold veins.<br>• **Flames:** `GPUParticles3D` (`flame_tongue.png`, additive, disk `r = 1.35 m`, licking `0.7–1.2 m` high).<br>• **Embers:** `GPUParticles3D` (`ember_spark.png`, additive, drifting up to `~2.4 m`).<br>• **Heat Soot:** Sparse rising dark soot wisps (`soft_mist.gdshader`).<br>• **Light:** Existing `MagmaGlow` `OmniLight3D` with subtle warm flicker. | Active while live; cleared immediately when quenched into rock + geyser. |
| **`BlazingBrazier`** (`blazing_brazier.gd`, `.tscn`) | Remove untextured square `Embers` from `.tscn` (keep `Vfx` + `FlameLight`). Build under `vfx_root` at `y = heat_origin_y` (`0.55 m`):<br>• **Flames:** Textured orange-gold flame tongues (`0.6–0.9 m` tall).<br>• **Embers:** Glowing rising ember sparks (`~1.6 m`).<br>• **Soot:** Light translucent charcoal wisps (`soft_mist.gdshader`). | • `lit = false`: stop flames/embers/soot, hide `FlameLight`.<br>• Squall sputter (`_squall_grace`): scale down `amount_ratio` & `speed_scale`, dim light.<br>• Oil fuse (`_oil_fuse_left > 0`): crank flame/ember `speed_scale` & bright flare before blast. |
| **`CampfireToy`** (`campfire_toy.gd`, `.tscn`) | Inherits `BlazingBrazier` VFX with wider ground-ring spread (`vfx_scale = 1.15`, `y = 0.42 m`), warm flame tongues + rising sparks + camp smoke wisps. Remove untextured square `Embers` from `.tscn`. | Same `BlazingBrazier` state transitions (`lit`, squall sputter, oil fuse). |
| **`ShipBoilerToy`** (`ship_boiler_toy.gd`, `.tscn`) | Inherits `BlazingBrazier` VFX with heavier industrial scale (`vfx_scale = 1.25`, `y = 0.85 m`) and denser dark boiler soot plume (`soot_scale = 1.6`). Remove untextured square `Embers` from `.tscn`. | Windproof against squalls; responds to `lit = false` (submerged) and oil fuse flare. |

### B. Electric / Charge (5)

| Prop | Visual & VFX Composition | Live State Transitions |
|---|---|---|
| **`ArcPylonHazard`** (`arc_pylon_hazard.gd`) | • **Arcs (`ElectricArcRig`, `PYLON` mode):** Jagged HDR cyan-white lightning ribbons snapping between crown sphere ↔ 3 coil rings AND whipping outward randomly up to `~3.2 m` (organically telegraphing the `3.5 m` shock reach).<br>• **Zaps:** Textured cyan electric zap/spark `GPUParticles3D` (`electric_zap.png`, additive) crackling around crown & coils.<br>• **Light:** Existing `ArcGlow` `OmniLight3D` pulsing with arc activity. | Always live while not proxied/cleared. |
| **`ElectrifiedGrateHazard`** (`electrified_grate_hazard.gd`) | • **Arcs (`ElectricArcRig`, `GRATE` mode):** Jagged cyan lightning ribbons snapping across the 6 vertical bars and top insulator coils (`2.7 × 2.1 m` span).<br>• **Zaps:** Textured cyan zap `GPUParticles3D` emitting across the grate bar plane.<br>• **Light:** Existing `GrateArcGlow` `OmniLight3D`. | • `discharge_timer > 0`: arcs & sparks off immediately, coil glow dim (clearly safe).<br>• `0 < discharge_timer <= 1.0`: subtle warning sputter sparks/short arcs as charge returns.<br>• `discharge_timer <= 0`: full arcs & sparks active. |
| **`SparkBoxToy`** (`spark_box_toy.gd`, `.tscn`) | Remove untextured square `ElectricArc` from `.tscn`. Build under `vfx_root` at `y = terminal_origin_y` (`0.45 m`):<br>• **Micro-Arcs (`ElectricArcRig`, `LOCAL_TERMINAL` mode):** Short `0.30–0.50 m` cyan arcs snapping across terminals.<br>• **Zaps:** Textured cyan zap/spark `GPUParticles3D`.<br>• **Light:** Subtle cyan `OmniLight3D` (`energy = 1.0`, `range = 3.5 m`, no shadows). | Live whenever not proxied/depleted. |
| **`HeavyBatteryToy`** (`heavy_battery_toy.gd`, `.tscn`) | Inherits `SparkBoxToy` VFX with larger terminal span (`vfx_scale = 1.3`, `y = 0.78 m`, arcs `0.45–0.70 m`, light `range = 4.5 m`). Remove untextured square `ElectricArc` from `.tscn`. | Live whenever not proxied/depleted. |
| **`RubberBumperToy`** (`rubber_bumper_toy.gd`, `.tscn`) | Remove untextured square `ChargedSparks` from `.tscn`. Build under `vfx_root` at `y = 0.28 m`:<br>• **Zaps:** Textured cyan zap `GPUParticles3D` across the `1.1 m` pad.<br>• **Surface Micro-Arcs:** Short surface-skimming cyan arcs across the bumper top. | Active ONLY when `is_charged()` (`_charge_left > 0`); completely quiet when uncharged. |

### C. Frost / Cryo (3)

| Prop | Visual & VFX Composition | Live State Transitions |
|---|---|---|
| **`CryoVentHazard`** (`cryo_vent_hazard.gd`) | **Delete** the flat translucent `CylinderMesh` cone! Under `_plume` (aligned via `_surface_basis()` to `surface_normal`, origin `y = 0.82 m` along local `+Y`):<br>• **Cryo Mist Stream:** `GPUParticles3D` (`soft_mist.gdshader`, cool icy cyan-white palette, spreading along local `+Y` out to `~4.0 m`, widening to `~1.5 m` radius).<br>• **Ice Crystals:** `GPUParticles3D` (`snowflake_crystal.png`, `elemental_sprite_mix.gdshader`, crisp pale-cyan snowflakes streaming down the 4 m cone so it is visually unmistakable from white steam). | • `plugged == true`: set `emitting = false` on both emitters so the plume dies out naturally rather than popping.<br>• Re-enables smoothly when unplugged. |
| **`CryoTankToy`** (`cryo_tank_toy.gd`, `.tscn`) | Remove untextured square `ColdMist` from `.tscn`. Build under `vfx_root` (`y = 0.60 m`):<br>• **Sinking Cold Mist:** Airy pale cyan-white `soft_mist.gdshader` puffs with gentle downward drift (`gravity.y = -0.18`) spilling off the crystal/tank.<br>• **Frost Crystals:** Drifting twinkling `snowflake_crystal.png` particles around the body. | Toggles `emitting = is_active_cooling()` (pauses cleanly when sky-exposed during Heatwave flares). |
| **`IceCoreToy`** (`ice_core_toy.gd`, `.tscn`) | Inherits `CryoTankToy` VFX at larger glacial scale (`vfx_scale = 1.3`, `y = 0.65 m`, richer mist & crystal glints). Remove untextured square `ColdMist` from `.tscn`. | Always active while live (`flare_shade_immune = true`). |

### D. Steam (1)

| Prop | Visual & VFX Composition | Live State Transitions |
|---|---|---|
| **`SteamLeakHazard`** (`steam_leak_hazard.gd`) | **Delete** the flat translucent `CylinderMesh` cone! Under `_jet` (aligned via `_surface_basis()` to `surface_normal`, origin `y = 0.76 m` along local `+Y`):<br>• **Billowing Steam Plume:** High-velocity `GPUParticles3D` (`soft_mist.gdshader`, warm sunlit bright white palette—zero blue tint—expanding cleanly along `+Y` to `~4.5 m` length and `~1.3 m` width).<br>• **High-Pressure Inner Streaks:** Fast velocity-aligned `steam_streak.png` wisps (`elemental_sprite_mix.gdshader`, `velocity_align = 1.0`, `particle_flag_align_y = true`) blasting out of the nozzle for the first `~2.5 m` to convey scalding pressure. | • `plugged == true`: set `emitting = false` cleanly.<br>• Cleared when frost-plugged into ice. |

### E. Oil / Volatile Fuel (4)

| Prop | Visual & VFX Composition | Live State Transitions |
|---|---|---|
| **`OilSeepHazard`** (`oil_seep_hazard.gd`) | • **Surface (`Visual`):** `elemental_surface.gdshader` (oil mode) on `_slick_mesh`—glossy dark tar with slow swirling subtle iridescent petroleum sheen.<br>• **Oil Fumes:** Sparse low-rising murky charcoal-amber vapor wisps (`soft_mist.gdshader`, `0.8–1.3 m` above basin).<br>• **Surface Bubbles:** Subtle dark glossy bubble/droplet pops (`oil_droplet.png`, `elemental_sprite_mix.gdshader`) across the `1.7 m` basin.<br>• **Frosted Rime Mist (inactive until frozen):** Quiet cool frost mist wisps (`soft_mist.gdshader`). | When `frozen_inert = true`: set surface shader `freeze_mix = 1.0`, stop oil fumes & bubbles, enable quiet frosted rime mist. |
| **`FuelDrumToy`** (`fuel_drum_toy.gd`, `.tscn`) | Remove untextured square `OilVapor` and `FuseSparks` from `.tscn`. Build under `vfx_root`:<br>• **Oil Vapor (`y = 0.76 m`):** Subtle dark murky oil fumes (`soft_mist.gdshader`) drifting off the drum.<br>• **Fuse Cluster (`y = 0.94 m`, off by default):** Wildly spraying orange-gold `ember_spark.png` sparks + sputtering `flame_tongue.png` licks + pulsing warm `OmniLight3D`. | • `_fusing == true`: enable fuse sparks, flames, and pulsing light (ramping intensity with fuse progress).<br>• `_defuse()`: stop fuse cluster immediately; keep calm oil vapor. |
| **`PressureTankToy`** (`pressure_tank_toy.gd`) | Build under `vfx_root`:<br>• **Unstable Valve Cluster (`y = 1.08 m`):** Quick pressurized dark-amber fuel hiss puffs (`soft_mist.gdshader`) + nervous intermittent amber-orange warning sparks (`ember_spark.png`) + subtle pulsing warm `OmniLight3D` (`range = 3.2 m`)—distinctly more volatile than `FuelDrumToy`.<br>• **Stabilized Frost Cluster (`y = 0.58 m`, off by default):** Sinking cool cryo mist + faint `snowflake_crystal.png` glints wrapping the tank. | • `frosted_timer > 0`: stop valve hiss/sparks/warm light; enable frost mist & crystals (fading intensity in the last `3.0 s` before expiration).<br>• `frosted_timer <= 0`: restore unstable valve hiss & sparks. |
| **`SuspendedLoadHazard` (fuel crate only)** (`suspended_load_hazard.gd`) | When `is_fuel_variant == true`, attach under `_crate.vfx_root` (so it moves and falls with the crate!):<br>• **Fuel Crate Fumes:** Murky dark-amber fuel vapor wisps + occasional faint ember warning glints drifting off the red crate seams. *(Non-fuel steel crate gets zero VFX.)* | Active while crate is live (suspended and falling) until detonation/clearing. |

### F. Thorn Vines (1)

| Prop | Visual & VFX Composition | Live State Transitions |
|---|---|---|
| **`ThornVinesHazard`** (`thorn_vines_hazard.gd`) | Build under `vfx_root` (aligned via `_surface_basis()` to `surface_normal` across the `2.4 × 2.4 m` patch):<br>• **Idle Briar Spores:** Slow drifting dark crimson-violet organic spore motes (`briar_spore.png`, `elemental_sprite_mix.gdshader`) telegraphing a living hazard.<br>• **Burn Cluster (off by default):** Bursting `flame_tongue.png` flames + `ember_spark.png` sparks + soot across the patch.<br>• **Brittle Frost Cluster (off by default):** Cool rime mist + twinkling `snowflake_crystal.png` glints. | • Default live: spores on.<br>• `ignited == true`: spores off, burn cluster on for the `0.6 s` burn-out.<br>• `brittle == true`: spores off, brittle frost cluster on so players see it is ready to shatter. |

### G. Wind (1)

| Prop | Visual & VFX Composition | Live State Transitions |
|---|---|---|
| **`WindFanToy`** (`wind_fan_toy.gd`) | Build under `vfx_root` at the exhaust mouth `(0, SHROUD_SIZE.y * 0.52, MOUTH_Z)`, oriented along local `-Z` (`FAN_LENGTH = 12.0 m`, `FAN_ANGLE = 22.0°`):<br>• **Airflow Streaks:** Continuous velocity-aligned translucent pale air streaks (`wind_wisp.png`, `elemental_sprite_mix.gdshader`, `velocity_align = 1.0`, `particle_flag_align_y = true`) streaming along `-Z` out to `~10–12 m` with `22°` cone spread.<br>• **Carried-Element Stream (5 lightweight presets or tinted dual emitters, off when `carry` empty):** Streams matching elemental particles down the 12 m cone whenever `wind_cone.carry` is loaded:<br>&nbsp;&nbsp;– **Fire:** blazing `flame_tongue.png` + `ember_spark.png` stream.<br>&nbsp;&nbsp;– **Frost:** billowing icy `soft_mist.gdshader` + `snowflake_crystal.png` stream.<br>&nbsp;&nbsp;– **Charge:** crackling cyan `electric_zap.png` stream.<br>&nbsp;&nbsp;– **Oil:** murky dark `oil_droplet.png` + dark mist stream.<br>&nbsp;&nbsp;– **Water:** bright cool `oil_droplet.png` spray + pale mist stream. | • Blowing (`not proxy_mode and not depleted and not is_held()`): airflow streaks active.<br>• Held/proxied/depleted: all emitters off.<br>• `wind_cone.carry` set: activate matching carried-element stream for `CARRY_DURATION` (2.5 s) and tint airflow subtly; turn off cleanly when `_carry_timer` expires. |

---

## 8. Lifecycle, Proxy Safety & Performance Rules

1. **Lazy build on first live, unencased activation (*encased gating is our call*):** `WorldHazard` and `ToyProp` subclasses build their `vfx_root` particle emitters and `ElectricArcRig` on the first live `_apply_mode()` when `not proxy_mode` and (for `ToyProp`) `not encased` (guarded by `_vfx_built`). Distant proxies (40–85 m) and toys buried inside solid voxel crusts (`encased == true`) therefore hold zero active GPU particle emitters and zero arc update ticks—preventing encased `WindFanToy` cones, sparks, or mist from clipping through solid rock/ice. Update `ToyProp.encased`'s setter and `probe_encased()` to invoke `_apply_mode()` when `encased` changes while in-tree so VFX wake up the instant the crust is breached.
2. **Surface shaders on `Visual` stay proxy-visible:** `LavaPoolHazard` and `OilSeepHazard` apply `elemental_surface.gdshader` in `_build_visuals()` so molten lava and dark iridescent oil already read nicely from 40–85 m before promotion.
3. **Clean disable on proxy / encased / clear / deplete:** When entering `proxy_mode`, `encased`, `cleared`, or `depleted`, all emitters under `vfx_root` have `emitting = false`, `ElectricArcRig.active = false`, and `vfx_root.visible = false`.
4. **Visibility AABBs & draw distance:** Every `GPUParticles3D` sets an explicit `visibility_aabb` covering its real plume/cone extent (e.g. `12 m` along `-Z` for `WindFanToy`, `4.5 m` along `+Y` for `CryoVent`/`SteamLeak`), `cast_shadow = SHADOW_CASTING_SETTING_OFF`, `local_coords = false` for drifting plumes/embers/wind so carried/moving toys leave natural trails, and `visibility_range_end = 55.0` (matching `Loot.NEAR` + fade margin).
5. **Conservative per-prop particle budgets:** Keep individual emitter `amount` lean (e.g. 12–28 particles per layer; ~20–45 total per prop), reusing cached materials/meshes so 10–15 nearby live hazards/toys stay comfortably inside frame budget.
6. **Clean `.tscn` migration:** Remove the old inline untextured `GPUParticles3D` sub-resources (`ember_quad`, `arc_quad`, `mist_quad`, `oil_quad`, `fuse_quad`, `spark_quad`) from the 9 existing `.tscn` toy scenes while preserving `Vfx` (`Node3D`) and `Vfx/FlameLight` (`OmniLight3D` where present).

---

## 9. Verification Strategy

Following the project's targeted-test rule:
- Add one focused headless verification script (`tests/verify_elemental_vfx.gd`) executed once the full implementation is complete, checking:
  1. All 9+ extracted textures exist in `game/look/vfx/textures/` and load as valid `Texture2D` resources.
  2. All 19 elemental hazards & toys build non-empty textured VFX under `Vfx` when live, with **zero** untextured `StandardMaterial3D` `GPUParticles3D` and **zero** placeholder flat cone meshes (`CryoVent`, `SteamLeak`).
  3. Distant proxies (`proxy_mode = true`) and buried encased toys (`encased = true`) keep `vfx_root.visible == false` and build/run zero active emitters, waking VFX up immediately once `encased` transitions to `false`.
  4. Key state transitions toggle emitters/uniforms properly (`BlazingBrazier` lit/unlit/oil fuse, `CryoVent` & `SteamLeak` plugged, `ElectrifiedGrate` discharged, `OilSeep` frozen inert, `PressureTank` frosted, `ThornVines` ignited & brittle, `RubberBumper` charged, `WindFan` carried elements Fire/Frost/Charge/Oil/Water, `SuspendedLoad` fuel vs steel crate).
- Re-run existing targeted hazard/toy tests (`tests/verify_hazards_and_chemistry.gd`, `tests/verify_toys_and_scatter.gd`) to confirm zero regressions.
- Manual visual spot-check in `white_room` / live city scene (or user playtest) to verify silhouette clarity, color separation (Cryo cyan+snowflakes vs Steam warm white+streaks, Oil dark iridescence vs Lava molten orange), and Fog Night blending.

---

## 10. What's Left to the Builder

- Inspecting contact sheets from `All In 1 Vfx Toolkit v2.1.unitypackage` to select the cleanest individual texture file within each specified candidate folder, downscaling to `<= 256×256` PNG, and normalizing sprite RGB/alpha channels.
- Exact particle counts, lifetimes, scale curves, color ramps, turbulence strengths, and arc spawn intervals (within the budgets and spatial extents defined in Sections 7–8).
- Exact `OmniLight3D` subtle flicker amplitudes and frequencies on `LavaPool`, `BlazingBrazier`, `ArcPylon`, `ElectrifiedGrate`, `FuelDrum` fuse, and `PressureTank`.
- Internal helper decomposition inside `elemental_vfx.gd` and `electric_arc_rig.gd`.
