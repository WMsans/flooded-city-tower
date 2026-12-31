# Uniform Carryable Landmark Toys & Zero-Self-Ignition Generation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eliminate all remaining POI self-burning and self-exploding by converting the four voxel-stamping `Landmark` cores into carryable `RigidBody3D` `ToyProp` scenes (with unlimited siphon scoops and floating cracked-ice sea-ice floes for `IceCoreToy`), removing downward fire/charge probes on existing toys, retiring legacy voxel `Loot` drums, and tightening landmark/scatter footing generation rules.

**Architecture:** All 9 world toys inherit `ToyProp` (`RigidBody3D`): the 4 new landmark-tier toys extend the existing element bases (`CampfireToy` & `ShipBoilerToy` → `BlazingBrazier`; `IceCoreToy` → `CryoTankToy`; `HeavyBatteryToy` → `SparkBoxToy`) with `max_scoops = -1`. `Landmarks` drops `landmark.gd` completely and spawns the 4 landmark `ToyProp` scenes with `85 m` proxies and flat/spaced footing checks, while `Exposure`, `Weather`, and `PoiAtmosphere` read unified toy groups and `Landmarks` helpers. No C++ `dk_voxel` changes are needed.

**Tech Stack:** Godot `4.8` (`Forward Plus`, `Jolt Physics`, GDScript), existing `dk_voxel` GDExtension, ImageMagick/Python (`PIL`) for `.tga` → `.png` conversion of `ice_crack` textures.

**Spec:** [docs/superpowers/specs/2026-12-30-uniform-carryable-landmark-toys-design.md](../specs/2026-12-30-uniform-carryable-landmark-toys-design.md)

## Global Constraints

- **No "freeze until player touches" hacks:** Every toy and terrain voxel runs live physics and chemistry from frame 1; safety comes purely from programmed non-downward-spreading toy logic and flat/spaced generation rules.
- **No C++ `dk_voxel` changes:** All work stays in GDScript, `.tscn`, `.tres`, assets, tests, and docs.
- **Cel Pipeline (`cel_effect.gd`, `leaf_seed.glsl`):** All imported `.glb` meshes live under `Visual` so `ToyProp._enforce_cel_materials()` strips stray imported colliders and clamps `StandardMaterial3D` to `roughness <= 0.80`, `metallic = 0.0`, `SPECULAR_DISABLED`.
- **Collision Layers (unchanged):** Layer `1` (`1`) terrain; Layer `2` (`2`) player (`mask = 13`); Layer `3` (`4`) all 9 `ToyProp` roots (`BODY_LAYER = 4`, `BODY_MASK = 15`); Layer `5` (`16`) all 9 `SiphonArea` nodes (`SIPHON_LAYER = 16`, `mask = 0`).
- **Targeted Testing (`AGENTS.md`):** Do NOT run tests before implementing or run test suites after every small task; write and run the focused verification suite (`tests/verify_toys_and_scatter.gd`) once the whole plan's implementation is in place.
- **External Asset Sources (copied into repo):**
  - `/home/jeremy/Pictures/slops/low poly/CozyCampfirePack-Free/glb/Campfire_StoneRing_Burning.glb` → `game/world/toys/assets/campfire_burning.glb`
  - `/home/jeremy/Pictures/slops/low poly/CozyCampfirePack-Free/glb/Campfire_StoneRing_Unlit.glb` → `game/world/toys/assets/campfire_unlit.glb`
  - `/home/jeremy/Pictures/slops/low poly/PSX_Heavy_Duty_Boiler_Room_v1.2_GLB/Models/GLB/01_Boilers_Machines/boiler_firetube.glb` → `game/world/toys/assets/boiler_firetube.glb`
  - `/home/jeremy/Development/Blender/ice_piece/ice_piece.glb` → `game/world/toys/assets/ice_piece.glb`
  - `/home/jeremy/Pictures/slops/low poly/barel/Car Battery by J-Toastie - hLVNyFYOOX.glb` → `game/world/toys/assets/car_battery.glb`
  - `/home/jeremy/Development/Unity/RayTraceVoxel/Assets/Textures/terrain_textures_vol2/ice_crack/T_ice_crack_{basecolor,normal,roughness,ambientOcclusion}.tga` → PNGs in `game/materials/textures/ice_crack/`

## Review Focus

1. **Unvisited `cryo` landmark above deep floodwater:** When `city.flood.level` rises well above an unvisited Seawall before the player enters `40 m`, `Landmarks._process()` must float the `cryo` proxy upward with `flood.level`, spawn the live `IceCoreToy` at `Loot.NEAR` without stalling on ground collision underwater, and keep it unfrozen on the water surface. *(Pinned in Task 4 & Task 5.)*
2. **Upright fire/electric toys on grass, timber, and listed ship decks vs. intentional contact:** Removing `Vector3.DOWN` and using local-space bowl/terminal horizontal probes must yield zero burning voxels and zero explosions over `4.5 s` on Anchor Island and a Freighter, while moving a fire toy next to a `FuelDrumToy` or shooting water at it still triggers reactions. *(Pinned in Task 2 & Task 5.)*
3. **`IceCoreToy` sea-ice crust budget guard:** Floating `IceCoreToy` in open water must respect both its `4.0 s` cooldown and `SeaIce.has_crust_near(global_position, 2.4)` so a stationary floating `IceCoreToy` does not stack multiple overlapping slabs or exhaust `Bodies`' cap. *(Pinned in Task 2, Task 3, & Task 5.)*
4. **Unlimited siphon scoops (`max_scoops = -1`) & extinguished refusal:** Siphoning any of the 4 landmark toys 5+ times in a row must never deplete or free it; an extinguished `CampfireToy` (`lit == false`) must still refuse siphoning until relit. *(Pinned in Task 2, Task 3, & Task 5.)*
5. **Zero stale `Landmark` class references after deleting `landmark.gd`:** `PoiAtmosphere`, `Exposure`, `Weather`, and `Landmarks` must compile and run cleanly with `landmark.gd` deleted, including when a live `CampfireToy` is moved, extinguished, or freed mid-run. *(Pinned in Task 4 & Task 5.)*

---

### Task 1: Import Landmark Toy `.glb` Assets & Cracked-Ice `Mat.ICE` Textures

**Files:**
- Create: `game/world/toys/assets/campfire_burning.glb`
- Create: `game/world/toys/assets/campfire_unlit.glb`
- Create: `game/world/toys/assets/boiler_firetube.glb`
- Create: `game/world/toys/assets/ice_piece.glb`
- Create: `game/world/toys/assets/car_battery.glb`
- Create: `game/materials/textures/ice_crack/ice_crack_albedo.png`
- Create: `game/materials/textures/ice_crack/ice_crack_normal.png`
- Create: `game/materials/textures/ice_crack/ice_crack_roughness.png`
- Create: `game/materials/textures/ice_crack/ice_crack_ao.png`
- Modify: `game/materials/city_materials.tres:10-13` (and `Mat.ICE` `id="5"` texture `ExtResource` references)

**Interfaces:**
- Produces: Godot-imported `.glb` scenes at `res://game/world/toys/assets/{campfire_burning,campfire_unlit,boiler_firetube,ice_piece,car_battery}.glb` (and logged native mesh AABBs for Task 3 scene scaling), plus cracked-ice `Mat.ICE` in `res://game/materials/city_materials.tres`.

- [ ] **Step 1: Copy the 5 `.glb` models into `game/world/toys/assets/`**

Copy the 5 source `.glb` files from their paths in Global Constraints to `game/world/toys/assets/{campfire_burning,campfire_unlit,boiler_firetube,ice_piece,car_battery}.glb`. Inspect each `.glb` JSON header (first chunk) to verify all textures are embedded; if any `.glb` references external image URIs, copy those referenced textures alongside it.

- [ ] **Step 2: Convert the 4 `ice_crack` `.tga` textures to `1024×1024` `.png` files**

Convert `T_ice_crack_basecolor.tga`, `T_ice_crack_normal.tga`, `T_ice_crack_roughness.tga`, and `T_ice_crack_ambientOcclusion.tga` from `/home/jeremy/Development/Unity/RayTraceVoxel/Assets/Textures/terrain_textures_vol2/ice_crack/` into `game/materials/textures/ice_crack/ice_crack_{albedo,normal,roughness,ao}.png` (`1024×1024`, RGB/L PNG) using Python PIL or `magick`.

- [ ] **Step 3: Wire `ice_crack` textures onto `Mat.ICE` in `game/materials/city_materials.tres`**

Update the 4 `ExtResource` paths (`9_c4i2g`, `10_big0p`, `11_0jwrn`, `12_vydy7`) used by `SubResource("5")` (`name = "Ice"`) in `game/materials/city_materials.tres` to point to `res://game/materials/textures/ice_crack/ice_crack_{albedo,ao,normal,roughness}.png` (clearing stale `uid://` attributes on those 4 lines so Godot regenerates valid UIDs on import).

- [ ] **Step 4: Run headless Godot asset import & measure native `.glb` bounds**

Run `godot --headless --path . --import --quit` (so Godot generates `.import` files for all new `.glb` and `.png` assets), then run a one-shot inline GDScript probe or quick command to print the combined mesh `AABB` of each of the 5 `.glb` scenes so Task 3 has exact scale factors and `CollisionShape3D` dimensions.

- [ ] **Step 5: Commit**

```bash
git add game/world/toys/assets/ game/materials/textures/ice_crack/ game/materials/city_materials.tres
git commit -m "assets: import landmark toy models and cracked-ice voxel textures"
```

---

### Task 2: Upgrade `ToyProp` Base, Element Toy Bases, `SeaIce`, and Retire Legacy `Loot` Drums

**Files:**
- Modify: `game/world/toys/toy_prop.gd`
- Modify: `game/world/toys/blazing_brazier.gd`
- Modify: `game/world/toys/cryo_tank_toy.gd`
- Modify: `game/world/toys/spark_box_toy.gd`
- Modify: `game/world/sea_ice.gd`
- Modify: `game/world/loot.gd`

**Interfaces:**
- Produces:
  - `ToyProp`:
    - `@export var sink_despawn_depth := 8.0`
    - `has_unlimited_scoops() -> bool` (`max_scoops < 0`)
    - `can_siphon() -> bool` (returns `true` when `max_scoops < 0` or `scoops_left > 0`)
    - `siphon_scoop() -> Dictionary` (does not decrement/deplete when `max_scoops < 0`)
    - virtual `_on_floating(depth: float, dt: float) -> void` (called from `_physics_process` when live, unheld, `buoyant == true`, and `depth > 0.0`)
  - `BlazingBrazier`:
    - `@export var windproof := false`
    - `@export var warm_reach := 6.0`
    - `@export var fuel_ignite_reach := 1.8`
    - `@export var geyser_scale := 1.0`
    - `@export var heat_origin_y := 0.55`
    - `@export var side_probe_len := 0.85`
    - `@export var top_probe_len := 0.55`
    - `@export var heat_radius := 0.85`
    - `@export var submerge_extinguish_depth := 0.35`
    - Optional `Visual/LitModel` and `Visual/UnlitModel` visibility swap in `_apply_lit_visuals()`
    - Local-space bowl probes only (`±global_basis.x`, `±global_basis.z`, `+global_basis.y` from `global_position + global_basis.y * heat_origin_y`) — **zero downward probe**
  - `CryoTankToy`:
    - `@export var cooling_reach := 6.0`
    - `@export var flare_shade_immune := false`
    - `@export var shatter_on_blast := true`
    - `@export var shatter_on_impact := true`
    - `@export var sea_ice_on_submerge := true`
    - `@export var frost_burst_radius := 2.8`
    - `@export var frost_burst_cooldown := 1.5` (enforced on unlimited-scoop fire-shot bursts; finite-scoop tanks still consume 1 scoop)
  - `SparkBoxToy`:
    - `@export var rubber_reach := 2.2`
    - `@export var fuel_reach := 1.5`
    - `@export var terminal_origin_y := 0.45`
    - `@export var side_probe_len := 0.85`
    - `@export var top_probe_len := 0.6`
    - `@export var water_arc_radius := 2.2`
    - Local-space terminal probes only (`±global_basis.x`, `±global_basis.z`, `+global_basis.y` from `global_position + global_basis.y * terminal_origin_y`) — **zero downward probe**
  - `SeaIce`:
    - `has_crust_near(at: Vector3, radius: float) -> bool` (checks horizontal XZ distance against live non-freed entries in `_crusts`)
  - `Loot`:
    - `Loot.deal(g)` returns only `&"slab"` items (zero `&"drum"` entries); `_spawn()` removes the `&"drum"` branch.

- [ ] **Step 1: Update `game/world/toys/toy_prop.gd` for unlimited scoops and `_on_floating()`**

Add `@export var sink_despawn_depth := SINK_DESPAWN_DEPTH` and `has_unlimited_scoops() -> bool`. Update `can_siphon()` and `siphon_scoop()` so `max_scoops < 0` never decrements `scoops_left` or depletes. In `_physics_process(dt)`, when `depth > 0.0` and `buoyant` is true, invoke `_on_floating(depth, dt)` after applying buoyancy forces; in the `else` sinking branch, compare against `sink_despawn_depth`. Add empty virtual `func _on_floating(_depth: float, _dt: float) -> void: pass`.

- [ ] **Step 2: Update `game/world/toys/blazing_brazier.gd` to remove downward fire probes and expose landmark parameters**

Add the `@export` parameters listed in Interfaces (`windproof`, `warm_reach`, `fuel_ignite_reach`, `geyser_scale`, `heat_origin_y`, `side_probe_len`, `top_probe_len`, `heat_radius`, `submerge_extinguish_depth`). Cache `@onready var lit_model := get_node_or_null(^"Visual/LitModel") as Node3D` and `@onready var unlit_model := get_node_or_null(^"Visual/UnlitModel") as Node3D`; toggle `lit_model.visible = lit` and `unlit_model.visible = not lit` (even in proxy mode if `lit` changes) inside `_apply_lit_visuals()`. In `_in_unsheltered_blizzard_squall()`, return `false` immediately when `windproof` is true. In `_on_shot()` and `_on_submerged()`, use `geyser_scale` and `submerge_extinguish_depth`. In `_tick_live()`, use `fuel_ignite_reach` and replace the 6 world-axis probes (deleting `[base, Vector3.DOWN, 0.7]`) with 5 local-space rays from `var origin := global_position + global_basis.y * heat_origin_y`: `[global_basis.x, side_probe_len]`, `[-global_basis.x, side_probe_len]`, `[global_basis.z, side_probe_len]`, `[-global_basis.z, side_probe_len]`, and `[global_basis.y, top_probe_len]`, stamping `heat_radius`.

- [ ] **Step 3: Update `game/world/toys/cryo_tank_toy.gd` to expose landmark parameters**

Add the `@export` parameters listed in Interfaces (`cooling_reach`, `flare_shade_immune`, `shatter_on_blast`, `shatter_on_impact`, `sea_ice_on_submerge`, `frost_burst_radius`, `frost_burst_cooldown`) and a `_burst_cd := 0.0` timer ticked down in `_tick_live(dt)`.
- In `_on_shot()`: when fire/hot shot hits and `_burst_cd <= 0.0`, call `frost_burst(frost_burst_radius)`; if `has_unlimited_scoops()`, set `_burst_cd = frost_burst_cooldown` without depleting, else decrement `scoops_left` and deplete if `<= 0`.
- In `_on_nearby_blast()`: if `shatter_on_blast`, shatter and `_deplete()`, else if `_burst_cd <= 0.0`, emit `frost_burst(frost_burst_radius)` and set `_burst_cd = frost_burst_cooldown`.
- In `_on_impact_collision(speed)`: guard with `if shatter_on_impact and speed > SHATTER_SPEED`.
- In `_on_submerged()`: return early if `not sea_ice_on_submerge`; guard scoop check with `has_unlimited_scoops() or scoops_left > 0` and only decrement/deplete when not unlimited.
- In `_tick_live()`: skip `_cooling_paused` sky-check when `flare_shade_immune` is true (always `_cooling_paused = false`).

- [ ] **Step 4: Update `game/world/toys/spark_box_toy.gd` to remove downward steel probes and expose landmark parameters**

Add the `@export` parameters listed in Interfaces (`rubber_reach`, `fuel_reach`, `terminal_origin_y`, `side_probe_len`, `top_probe_len`, `water_arc_radius`). Use them in `_on_shot()` and `_tick_live()`. Replace the 6 world-axis probes (deleting `[base, Vector3.DOWN, 0.7]`) with 5 local-space rays from `var origin := global_position + global_basis.y * terminal_origin_y`: `±global_basis.x`, `±global_basis.z` (length `side_probe_len`), and `+global_basis.y` (length `top_probe_len`).

- [ ] **Step 5: Add `SeaIce.has_crust_near(at: Vector3, radius: float) -> bool` in `game/world/sea_ice.gd`**

Iterate `_crusts`; for any valid, non-queued-for-deletion `RigidBody3D`, return `true` if `Vector2(body.global_position.x - at.x, body.global_position.z - at.z).length() <= radius`. Return `false` otherwise.

- [ ] **Step 6: Retire legacy voxel `&"drum"` spawns in `game/world/loot.gd`**

Remove the `g.get_spawn_points(&"drum")` loop from `Loot.deal(g)` and the `&"drum"` match arm from `Loot._spawn(e)`, updating the class doc comment to reflect concrete overhangs (`&"slab"`) only.

- [ ] **Step 7: Commit**

```bash
git add game/world/toys/toy_prop.gd game/world/toys/blazing_brazier.gd game/world/toys/cryo_tank_toy.gd game/world/toys/spark_box_toy.gd game/world/sea_ice.gd game/world/loot.gd
git commit -m "feat(toys,world): add unlimited scoops, remove downward probes, and retire voxel Loot drums"
```

---

### Task 3: Author the Four Carryable Landmark `ToyProp` Scripts & Scenes

**Files:**
- Create: `game/world/toys/campfire_toy.gd`
- Create: `game/world/toys/campfire_toy.tscn`
- Create: `game/world/toys/ship_boiler_toy.gd`
- Create: `game/world/toys/ship_boiler_toy.tscn`
- Create: `game/world/toys/ice_core_toy.gd`
- Create: `game/world/toys/ice_core_toy.tscn`
- Create: `game/world/toys/heavy_battery_toy.gd`
- Create: `game/world/toys/heavy_battery_toy.tscn`

**Interfaces:**
- Consumes: Task 1 `.glb` assets under `res://game/world/toys/assets/`; Task 2 base classes (`BlazingBrazier`, `CryoTankToy`, `SparkBoxToy`), `ToyProp._on_floating()`, and `SeaIce.has_crust_near()`.
- Produces:
  - `class_name CampfireToy extends BlazingBrazier` (`res://game/world/toys/campfire_toy.tscn`)
  - `class_name ShipBoilerToy extends BlazingBrazier` (`res://game/world/toys/ship_boiler_toy.tscn`)
  - `class_name IceCoreToy extends CryoTankToy` (`res://game/world/toys/ice_core_toy.tscn`)
  - `class_name HeavyBatteryToy extends SparkBoxToy` (`res://game/world/toys/heavy_battery_toy.tscn`)

- [ ] **Step 1: Create `CampfireToy` script & scene (`campfire_toy.gd`, `campfire_toy.tscn`)**

Create `campfire_toy.gd` (`class_name CampfireToy extends BlazingBrazier`). Author `campfire_toy.tscn` with root `RigidBody3D`:
- `max_scoops = -1`, `toy_mass = 22.0`, `buoyant = false`, `carry_offset = Vector3(0.0, -0.32, -1.85)`, `windproof = false`, `warm_reach = 6.5`, `fuel_ignite_reach = 1.8`, `geyser_scale = 1.0`, `heat_origin_y = 0.42`, `side_probe_len = 0.85`, `top_probe_len = 0.55`, `submerge_extinguish_depth = 0.35`.
- Low custom CoM (`center_of_mass_mode = 1`, `center_of_mass = Vector3(0, 0.14, 0)`), fitted wide flat `CylinderShape3D` root collider matching scaled `campfire_burning.glb` (`~1.1–1.25 m` diameter, `~0.45 m` height).
- Under `Visual`: `LitModel` instancing `campfire_burning.glb` (`visible = true`) and `UnlitModel` instancing `campfire_unlit.glb` (`visible = false`), both uniformly scaled from Task 1 AABB measurements with bottom resting at `y = 0`.
- Under `Vfx`: `Embers` (`GPUParticles3D`, `visibility_range_end = 70.0`) and `FlameLight` (`OmniLight3D`, `omni_range = 7.0`).
- `SiphonArea` (`Area3D`, `collision_layer = 16`, `collision_mask = 0`, `SphereShape3D` radius `1.1`).

- [ ] **Step 2: Create `ShipBoilerToy` script & scene (`ship_boiler_toy.gd`, `ship_boiler_toy.tscn`)**

Create `ship_boiler_toy.gd` (`class_name ShipBoilerToy extends BlazingBrazier`). Author `ship_boiler_toy.tscn` with root `RigidBody3D`:
- `max_scoops = -1`, `toy_mass = 36.0`, `buoyant = false`, `carry_offset = Vector3(0.0, -0.38, -2.15)`, `windproof = true`, `warm_reach = 8.0`, `fuel_ignite_reach = 2.2`, `geyser_scale = 1.0`, `heat_origin_y = 0.80`, `side_probe_len = 1.15`, `top_probe_len = 0.65`, `submerge_extinguish_depth = 0.55`.
- Low custom CoM (`center_of_mass = Vector3(0, 0.30, 0)`), fitted `BoxShape3D` or `CylinderShape3D` root collider matching scaled `boiler_firetube.glb` (`~1.2–1.5 m` chunky carryable boiler proportion, bottom at `y = 0`).
- Under `Visual`: `BoilerModel` instancing `boiler_firetube.glb`.
- Under `Vfx`: `Embers` (`GPUParticles3D` sparks/furnace glow) and `FlameLight` (`OmniLight3D`, `omni_range = 8.0`).
- `SiphonArea` (`Area3D`, `collision_layer = 16`, `collision_mask = 0`, `SphereShape3D` radius `1.25`).

- [ ] **Step 3: Create `IceCoreToy` script & scene (`ice_core_toy.gd`, `ice_core_toy.tscn`)**

Create `ice_core_toy.gd` (`class_name IceCoreToy extends CryoTankToy`):
- Constants: `const FLOE_COOLDOWN := 4.0`, `const FLOE_CHECK_RADIUS := 2.4`, `const FLOE_MIN_DEPTH := 0.15`.
- Override `_on_floating(depth: float, _dt: float)` to freeze a floating cracked-ice `Mat.ICE` slab in open water when `depth > FLOE_MIN_DEPTH`, `_ice_cd <= 0.0`, `is_instance_valid(city.sea_ice)`, and `not city.sea_ice.has_crust_near(global_position, FLOE_CHECK_RADIUS)`: call `city.sea_ice.crust(global_position, [get_rid()])`, and if a slab spawns, set `_ice_cd = FLOE_COOLDOWN` (never decrementing scoops or depleting).
Author `ice_core_toy.tscn` with root `RigidBody3D`:
- `max_scoops = -1`, `toy_mass = 26.0`, `buoyant = true`, `float_height = 0.45`, `carry_offset = Vector3(0.0, -0.30, -1.95)`, `cooling_reach = 7.5`, `flare_shade_immune = true`, `shatter_on_blast = false`, `shatter_on_impact = false`, `sea_ice_on_submerge = false`, `frost_burst_radius = 3.0`, `frost_burst_cooldown = 1.5`.
- Low custom CoM, fitted root `CollisionShape3D` matching scaled `ice_piece.glb` (`~1.0–1.25 m` glacial chunk, bottom at `y = 0`).
- Under `Visual`: `IceModel` instancing `ice_piece.glb`.
- Under `Vfx`: `ColdMist` (`GPUParticles3D`, `visibility_range_end = 70.0`).
- `SiphonArea` (`Area3D`, `collision_layer = 16`, `collision_mask = 0`, `SphereShape3D` radius `1.15`).

- [ ] **Step 4: Create `HeavyBatteryToy` script & scene (`heavy_battery_toy.gd`, `heavy_battery_toy.tscn`)**

Create `heavy_battery_toy.gd` (`class_name HeavyBatteryToy extends SparkBoxToy`). Author `heavy_battery_toy.tscn` with root `RigidBody3D`:
- `max_scoops = -1`, `toy_mass = 28.0`, `buoyant = false`, `carry_offset = Vector3(0.0, -0.30, -1.90)`, `rubber_reach = 2.8`, `fuel_reach = 1.8`, `terminal_origin_y = 0.50`, `side_probe_len = 0.95`, `top_probe_len = 0.65`, `water_arc_radius = 2.8`.
- Low custom CoM (`center_of_mass = Vector3(0, 0.18, 0)`), fitted `BoxShape3D` root collider matching scaled `car_battery.glb` (`~0.85–1.05 m` heavy industrial battery, bottom at `y = 0`).
- Under `Visual`: `BatteryModel` instancing `car_battery.glb`.
- Under `Vfx`: `ElectricArc` (`GPUParticles3D`, `visibility_range_end = 70.0`).
- `SiphonArea` (`Area3D`, `collision_layer = 16`, `collision_mask = 0`, `SphereShape3D` radius `1.1`).

- [ ] **Step 5: Commit**

```bash
git add game/world/toys/campfire_toy.* game/world/toys/ship_boiler_toy.* game/world/toys/ice_core_toy.* game/world/toys/heavy_battery_toy.*
git commit -m "feat(toys): author carryable Campfire, ShipBoiler, IceCore, and HeavyBattery landmark toys"
```

---

### Task 4: Refactor `Landmarks`, Tighten `ToyProps` Scatter, and Update Consumers

**Files:**
- Delete: `game/world/landmark.gd` (and `game/world/landmark.gd.uid` if present)
- Modify: `game/world/landmarks.gd`
- Modify: `game/world/toy_props.gd`
- Modify: `game/look/atmosphere/poi_atmosphere.gd`
- Modify: `game/player/exposure.gd`
- Modify: `game/run/weather.gd`

**Interfaces:**
- Consumes: Task 3 scenes (`campfire_toy.tscn`, `ship_boiler_toy.tscn`, `ice_core_toy.tscn`, `heavy_battery_toy.tscn`) and Task 2 exports (`warm_reach`, `cooling_reach`, `is_lit()`, `is_active_cooling()`).
- Produces:
  - `Landmarks`:
    - `const SCENES := {&"embers": ..., &"boiler": ..., &"cryo": ..., &"mast": ...}`
    - `const DROWN_HEIGHT := 0.7`, `const PROXY_RANGE := 85.0`, `const PROXY_MARGIN := 15.0`
    - `static func deal(g: CityTerrainGenerator) -> Array[Dictionary]` returning `[{kind: StringName, at: Vector3, approach: Vector3}]`
    - `func live_toy(plan_idx: int) -> ToyProp` (returns live spawned `ToyProp` or `null` if not spawned / freed / depleted)
  - `ToyProps`:
    - `const FLAT_MAX_DELTA := 0.28`, `const SHIP_FLAT_MAX_DELTA := 0.40`
    - Enforces `>= MIN_SPACING (4.0 m)` horizontally from ALL `Landmarks.deal(g)` positions (in addition to `>= REACTIVE_SAFE_DIST (10.0 m)` between `fuel_drum` and `HAZARD_LANDMARKS`).

- [ ] **Step 1: Delete `game/world/landmark.gd` (and its `.uid` file)**

Remove the obsolete voxel-stamping `Landmark` class completely.

- [ ] **Step 2: Refactor `game/world/landmarks.gd` to spawn carryable `ToyProp` landmarks with safe flat placement and proxies**

Rewrite `Landmarks` (`extends Loot`) with:
- `SCENES` mapping `&"embers"`, `&"boiler"`, `&"cryo"`, `&"mast"` to the 4 Task 3 scenes; `DROWN_HEIGHT := 0.7`, `PROXY_RANGE := 85.0`, `PROXY_MARGIN := 15.0`.
- `lay()` mirroring `ToyProps.lay()`: cleans up previous children & `_proxy_root`, calls `deal(city.generator)`, stamps `e["idx"] = i`, creates `proxy_mode = true` instances with `visibility_range_end = PROXY_RANGE` / `PROXY_MARGIN`, stores in `_proxies[i]`, clears `_live`, emits `laid`.
- `_process(dt)`:
  - Custom spawn loop (replacing `super._process(dt)` so floating `&"cryo"` works cleanly over deep water!):
    - Every `0.5 s`, first update proxies: for `&"cryo"` proxies where `city.flood.level > at.y`, float `proxy.position.y = city.flood.level` and update `plan[idx]["at"].y = city.flood.level` (never flood-deleting `&"cryo"`!). For non-`&"cryo"` proxies, free and remove from `_waiting` once `city.flood.level > at.y + 1.5`.
    - For each waiting `idx` within `Loot.NEAR` (`40 m`) of any player: if `e.kind == &"cryo"` and `city.flood.level > e.at.y - 0.5`, spawn immediately on the water surface (`e.at.y = maxf(e.at.y, city.flood.level)`); otherwise require `city.world.is_area_ready(AABB(at - Vector3(2, 2, 2), Vector3(4, 4, 4)), true)` before calling `_spawn(e)`.
- `_spawn(e)`: frees `_proxies[idx]`, instantiates `SCENES[e.kind]`, sets `prop.position = e.at + Vector3.UP * 0.12`, calls `prop.setup(city, e.get("approach", Vector3.FORWARD), false)`, stores `_live[idx] = prop`, adds child.
- `live_toy(plan_idx: int) -> ToyProp`: returns the valid, non-depleted `ToyProp` from `_live.get(plan_idx)` or `null`.
- Safe flat placement in `deal(g)` / `_stand(g, poi, chests, kind)`:
  - Collect `chests` from `g.get_chest_spots()`.
  - Scan center-outward rings (`ring = 0..7`, `8` angles per ring, step `2.5 m`), preferring lower/mid dry plaza bands first for `&"embers"` on `&"island"` (`y <= box.position.y + (box.size.y * 0.65)`) before falling back to full height, so `CampfireToy` prefers the open island plaza over a ruined building peak.
  - Validate each candidate footing `p` (`y >= 1.2`, solid at `p`, air at `p + 0.7` and `p + 1.6`, binary-refined surface `y`):
    - Flatness: 4 cardinal neighbors at `0.55 m` within `<= 0.35 m` (`<= 0.45 m` on `&"ship"`).
    - Chest spacing: `>= 2.5 m` 3D from every chest spot.
    - Side-wall clearance for `&"embers"` and `&"boiler"`: 8 horizontal probes at `r = 0.85 m` and `r = 1.5 m`, heights `y + 0.5 m` and `y + 1.1 m`, rejecting any solid voxel of `Mat.TIMBER`, `Mat.ICE`, `Mat.SNOW`, `Mat.FUEL`, `Mat.CHAR`.
  - Keep a relaxed fallback scan (accepting any dry solid with headroom and chest spacing if the strict pass finds none) so every picked POI still receives its landmark cleanly.

- [ ] **Step 3: Tighten `game/world/toy_props.gd` scatter rules**

Update `ToyProps`:
- Split flatness tolerance: `FLAT_MAX_DELTA := 0.28` on non-ship POIs, `SHIP_FLAT_MAX_DELTA := 0.40` on `&"ship"` (pass `max_delta` into `_is_flat()`).
- In `deal(g)`, collect `all_landmarks: Array[Vector3]` (all 4 kinds) alongside `hazard_landmarks: Array[Vector3]` (`HAZARD_LANDMARKS`), and in `_is_spaced_ok()` enforce `Vector2(p.x - lm.x, p.z - lm.z).length() >= MIN_SPACING` (`4.0 m`) against every entry in `all_landmarks`, while keeping `REACTIVE_SAFE_DIST` (`10.0 m` 3D) between `fuel_drum` and `hazard_landmarks`.
- Update `is_footing_safe_for(g, kind, p)` to match non-downward-spreading toys:
  - `&"brazier"`: check bowl-height side/top clearance (`r in [0.75, 1.5]`, `y + 0.45` and `y + 1.05`) against `[Mat.TIMBER, Mat.ICE, Mat.SNOW, Mat.CHAR, Mat.FUEL]` (only where `g.is_solid(probe)` — standing upright on flat grass/overgrowth is now safe!).
  - `&"spark_box"`: check terminal-height side/top clearance (`r in [0.75, 1.5]`, `y + 0.45` and `y + 1.05`) against `[Mat.STEEL, Mat.RUSTED_STEEL]` (only where `g.is_solid(probe)` — standing upright on flat steel deck is now safe!).
  - `&"fuel_drum"`: keep checking footing + neighborhood against `[Mat.CHAR, Mat.FUEL]`.

- [ ] **Step 4: Update `game/look/atmosphere/poi_atmosphere.gd`, `game/player/exposure.gd`, and `game/run/weather.gd`**

- `poi_atmosphere.gd`:
  - Replace all `Landmark.CORE` references with `Landmarks.DROWN_HEIGHT`.
  - Store `"plan_idx": i` on each landmark anchor (`_smoke_anchors`, `_mist_anchors` where `MistKind.CRYO`, `_storm_anchors`) and store `_city: CityWorld` reference in `lay(city)`.
  - In `_check_flood_submergence(flood_level)`: for `MistKind.CRYO` anchors, keep `dead = false` and float `anchor.pos.y = maxf(float(anchor.pos.y), flood_level)` instead of killing them.
  - Add `_sync_live_landmarks()` called during update: if `_city != null and _city.landmarks != null`, for each landmark anchor with `plan_idx >= 0`, query `var toy := _city.landmarks.live_toy(plan_idx)`:
    - If `toy != null`: update `anchor.pos = toy.global_position`; for smoke anchors (`BlazingBrazier`), set `anchor.paused = not toy.is_lit()` (skip rendering while `paused`, resume if relit!).
- `exposure.gd`:
  - In `_fire_near()`: compare distance against `maxf(FIRE_REACH, b.warm_reach)`.
  - In `_cold_near()`: compare distance against `maxf(COLD_REACH, c.cooling_reach)` and delete the obsolete `if city.landmarks != null: for child in city.landmarks.get_children(): if child is Landmark:` loop.
- `weather.gd`:
  - In `_near_cryo()`: compare distance against `FLARE_RADIUS + maxf(3.0, c.cooling_reach * 0.5)` and delete the obsolete `city.landmarks` `Landmark` loop.
  - In `_quench_exposed_fires()`: remove the obsolete `city.landmarks.source_at(...)` check.

- [ ] **Step 5: Commit**

```bash
git add -A game/world/landmark.gd game/world/landmark.gd.uid game/world/landmarks.gd game/world/toy_props.gd game/look/atmosphere/poi_atmosphere.gd game/player/exposure.gd game/run/weather.gd
git commit -m "refactor(world,atmosphere,weather): replace voxel Landmarks with carryable ToyProps and tighten scatter"
```

---

### Task 5: Focused Verification Suite (Static Invariants + Live-World Soak) & Design Docs Sync

**Files:**
- Modify: `tests/verify_toys_and_scatter.gd`
- Modify: `docs/design-docs/flooded_city_tower_gdd.md`
- Modify: `docs/design-docs/archipelago-and-pois.md`
- Modify: `docs/design-docs/elements-and-materials.md`

**Interfaces:**
- Consumes: All deliverables from Tasks 1–4.
- Produces: Focused automated headless verification covering static placement invariants, all 9 `ToyProp` scenes, all 5 Review Focus failure modes, and a live-world Anchor Island + Freighter zero-self-ignition soak test; synced design docs.

- [ ] **Step 1: Extend `tests/verify_toys_and_scatter.gd` with Landmark Toy, Loot, Review Focus, and Live-World Soak Checks**

Add focused checks to `tests/verify_toys_and_scatter.gd` covering:
1. **Static invariants (across `SEEDS = [1, 7, 42, 108, 999]`):**
   - `Loot.deal(g)` contains **zero** `&"drum"` entries.
   - `Landmarks.deal(g)` entries are non-empty, dry (`y >= 1.2`), spaced `>= 2.5 m` from chests, and `>= 4.0 m` horizontally from every `ToyProps.deal(g)` entry (plus `>= 10.0 m` 3D from every `fuel_drum`).
   - Update existing `_has_forbidden_in_ring()` assertions for `brazier` and `spark_box` to match Task 4's side/top bowl/terminal-height wall clearance rule (`g.is_solid(probe)` at `y + 0.45` and `y + 1.05`, since standing upright on flat grass/steel floor no longer leaks downward).
   - `CityMaterialSet` `Mat.ICE` (`id 5`) albedo points to `ice_crack_albedo.png`.
2. **All 9 toy scenes & Review Focus unit checks:**
   - Every scene in `ToyProps.SCENES` (5) AND `Landmarks.SCENES` (4) instantiates as `RigidBody3D` + `ToyProp`, has root `CollisionShape3D`, Layer-5 `SiphonArea`, `Visual`, `Vfx`, and sets `freeze == true` / `collision_layer == 0` in `proxy_mode`.
   - All 4 `Landmarks.SCENES` have `max_scoops < 0` (`has_unlimited_scoops() == true`), survive 6 consecutive `siphon_scoop()` calls without depleting, and `CampfireToy` refuses siphoning when `lit == false` (toggling `LitModel` / `UnlitModel` visibility).
   - `ShipBoilerToy` has `windproof == true` and `geyser_scale == 1.0`.
   - `IceCoreToy` has `buoyant == true`, `flare_shade_immune == true`, `shatter_on_blast == false`, `shatter_on_impact == false`.
   - Zero script parse/load errors on `PoiAtmosphere`, `Exposure`, `Weather`, `Landmarks` with `landmark.gd` deleted.
3. **Live-World Zero-Self-Ignition Soak + Intentional Reaction Checks (real `CityWorld` headless soak on seed `42`):**
   - Boot a headless `CityWorld` (seed `42`), stream chunks around the Anchor Island and nearest Ship (wait until `is_area_ready`), spawn their `Landmarks` (`CampfireToy`, `ShipBoilerToy`) and `ToyProps` (`BlazingBrazier`, `FuelDrumToy`, `RubberBumperToy`), and advance physics + voxel chemistry for `~4.5 s` (`270` physics frames at `1/60 s`, or real-time wait in `_physics_process`!) with zero player input:
     - Assert `world.get_burning_points(poi_aabb.grow(6.0), 16).is_empty()` on BOTH the Anchor Island and the Freighter!
     - Assert `world.exploded` fired `0` times and every spawned `FuelDrumToy` has `not is_fusing()` and `not depleted`!
   - Positive intentional reaction checks (in the same live world):
     - Move a `CampfireToy` within `1.0 m` of a `FuelDrumToy`, step `0.6 s`, assert `drum.is_fusing() == true`.
     - Float an `IceCoreToy` on open floodwater (`depth > 0.3 m`), verify `_on_floating()` spawns a `SeaIce` crust and `SeaIce.has_crust_near(ice.global_position, 2.4) == true`, and calling `_on_floating()` again does NOT spawn a second overlapping slab.
     - Verify an unvisited `Landmarks` `&"cryo"` proxy floats up with `city.flood.level` instead of being deleted when `flood.level` rises `+5.0 m` above its initial spawn height.

- [ ] **Step 2: Run the focused verification suite once (per `AGENTS.md`)**

Run:
```bash
godot --headless --path . --script res://tests/verify_toys_and_scatter.gd
```
Expected: Exit code `0` and `ALL CHECKS PASSED (...)` with zero errors or warnings about missing textures or `Landmark` class references. Fix any reported issues and re-run until green.

- [ ] **Step 3: Sync Design Docs**

Update `docs/design-docs/flooded_city_tower_gdd.md`, `docs/design-docs/archipelago-and-pois.md`, and `docs/design-docs/elements-and-materials.md` to reflect:
- The 9 uniform carryable `ToyProp`s (5 scatter + 4 landmark-tier unlimited-scoop props: `CampfireToy`, `ShipBoilerToy`, `IceCoreToy`, `HeavyBatteryToy`).
- Removal of voxel-stamping `Landmark` cores and legacy voxel `Loot` drums, plus non-downward-spreading directional bowl/terminal rules.
- Floating `IceCoreToy` iceberg + cracked-ice `SeaIce` floe freezing.

- [ ] **Step 4: Commit**

```bash
git add tests/verify_toys_and_scatter.gd docs/design-docs/flooded_city_tower_gdd.md docs/design-docs/archipelago-and-pois.md docs/design-docs/elements-and-materials.md
git commit -m "test,docs: verify zero-self-ignition landmark toys and sync design docs"
```
