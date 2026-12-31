# Physics-Driven Low-Poly Toys, Modular Voxel Obstacles & Organic POI Scatter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> **Testing rule (`AGENTS.md`):** Do **not** run tests before implementing or run full test suites after every task. Implement Tasks 1–5 cleanly (running `tools/build.sh` once after Task 1's C++ changes), then run the single focused verification script in Task 6 once the full implementation is in place.

**Goal:** Replace the sloppy, self-detonating POI challenge set-pieces and voxelized toy blobs with three POI-agnostic modular voxel obstacle stamps, five carryable (`Ctrl`) & sprayer-triggerable low-poly `RigidBody3D` physics toys, weather-reactive survival interactions, and a safe organic POI scatter verified across seeds.

**Architecture:** C++ `CityTerrain` removes all contrived challenge anchors/set-pieces and instead stamps three self-rooting modular voxel obstacles (`LOOKOUT_TOWER`, `HOLLOW_SHELL`, `ICE_MONOLITH`) onto any POI via one shared footing/headroom validator. In GDScript, `ToyProp` becomes a clean non-voxelized `RigidBody3D` base on Layer 3 (`bit 4`) with Layer-5 `SiphonArea`, buoyancy, terrain-ready freeze guard, `Ctrl` spring-follow carry, and intentional shot/proximity/weather reactions. `ToyProps.deal()` scatters toys organically across POIs with strict reactive distance (`>= 10 m`) and footing-material exclusions (`CityTerrainGenerator.get_material()`).

**Tech Stack:** Godot `4.8` (`Forward Plus`, `Jolt Physics`), GDScript, C++17 (`dk_voxel` GDExtension built via `tools/build.sh`).

**Spec:** [docs/superpowers/specs/2026-12-30-physics-toys-and-sandbox-scatter-design.md](../specs/2026-12-30-physics-toys-and-sandbox-scatter-design.md)

## Global Constraints

- **Engine & Build:** Godot `4.8`, `Jolt Physics`, C++ extension rebuilt via `tools/build.sh` (which also compiles `addons/dk_voxel/src/selftest.cpp`).
- **Collision Layers:** Layer `1` (bit `1`) = terrain/fragments; Layer `2` (bit `2`) = `Player` (`collision_mask = 13` = `1 | 4 | 8`); Layer `3` (bit `4`) = live `ToyProp` `RigidBody3D` (`collision_layer = 4`, `collision_mask = 15`); Layer `4` (bit `8`) = `TerrainDebris` / `Pickup` solid body; Layer `5` (bit `16`) = `ToyProp` `SiphonArea` (`collision_layer = 16`, `collision_mask = 0`).
- **Zero Voxelization & Zero Passive Leaks:** Toys never call `world.build_*` / `world.dig_*` and never leak passive oil, fire, or ground current at spawn.
- **Cel Pipeline:** Imported `StandardMaterial3D` materials inside `Visual` remain clamped to `roughness <= 0.80`, `metallic = 0.0`, `SPECULAR_DISABLED`; `_enforce_cel_materials(visual_root)` only inspects `Visual`, never removing the `RigidBody3D` root's `CollisionShape3D`.
- **Streaming Boundary:** Live toys spawn inside `Loot.NEAR` (`40.0 m`); distant proxies render out to `85.0 m` with `proxy_mode = true` (frozen, zero collision, hidden VFX).
- **Testing Discipline (`AGENTS.md`):** Keep `selftest.cpp` compiling; run only the single focused verification script in Task 6 once all tasks are implemented.

## Review Focus

1. **Steel-deck Ship/Spire footing vs. `SparkBoxToy`:** Freighter decks are mostly `CITY_STEEL`/`CITY_RUSTED_STEEL`; if `ToyProps.deal()` cannot find a non-steel footing for a rolled `spark_box`, it must fall back to a non-steel-sensitive toy (`rubber_pad` / `cryo_tank`) or skip cleanly rather than placing `spark_box` on steel or hanging. *(Pinned in Task 5 & verified in Task 6.)*
2. **`HOLLOW_SHELL` entrance orientation & bounds:** `find_obstacle_spot()` must verify `2.5 m` of open air in front of the `CITY_GLASS` entrance across cardinal yaws and expand `poi.bmin`/`poi.bmax` before `feature_ceiling`, so no shell opens into a cliff or gets clipped by POI bounds. *(Pinned in Task 1 & verified in Task 6.)*
3. **`BlazingBrazier` Blizzard extinguish & relight block:** Unsheltered Blizzard squalls must extinguish the brazier after `~2.0 s`, block re-ignition until sheltered (or squall ends), stop warming (`Exposure._fire_near()`), and stop yielding fire scoops while `lit == false`—then allow re-ignition cleanly once sheltered. *(Pinned in Tasks 3–4 & verified in Task 6.)*
4. **`CryoTankToy` water-drop Sea-Ice seating & scoop burn:** Dropping a `CryoTankToy` into water must exclude its own RID in `SeaIce.crust()` / `Bodies.spawn()` so the slab spawns directly beneath it, seat the tank above `flood.level + SeaIce.HALF_THICK`, enforce a `3.0 s` cooldown, and consume exactly `1` scoop per slab (depleting cleanly after 3). *(Pinned in Tasks 2–3 & verified in Task 6.)*
5. **Carry lifecycle safety (`Ctrl` vs. cliff `Climb Down`, freed held toy, wall clipping):** Aiming at a toy near a ledge must prioritize `Hold` over `Climb Down`; clamping the carry target against Layer `1` prevents shoving toys through walls; and if a held toy detonates/depletes or the player climbs/swims/dies, `held_toy` clears cleanly and restores collision exceptions without dangling references. *(Pinned in Task 4 & verified in Task 6.)*

---

## File Structure Map

| File | Responsibility |
|---|---|
| `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}` | Remove `CityChallengeAnchor` & contrived set-pieces; implement modular `place_natural_obstacles()` (`LOOKOUT_TOWER`, `HOLLOW_SHELL`, `ICE_MONOLITH`) with universal `find_obstacle_spot()`; restore `ISLAND` to `place_pedestals()`. |
| `addons/dk_voxel/src/terrain/terrain_resources.{h,cpp}` | Remove `get_challenge_anchors()` GDExtension method/binding; keep `get_chest_spots()` `lock_mode` (`0/1/2`) and `get_material()`. |
| `game/world/landmarks.gd` | Place Ship `boiler` via `_stand(g, e.aabb)` directly (drop `get_challenge_anchors()` dependency). |
| `game/world/bodies.gd`, `game/world/sea_ice.gd` | Add optional `exclude: Array[RID] = []` to `Bodies.spawn()` / `_spot()` / `_fits()` and `SeaIce.crust()`. |
| `game/world/toys/toy_prop.gd` | `RigidBody3D` base: Layer 3 physics, proxy mode, terrain-ready freeze guard, buoyancy/flood, blast impulses, `Ctrl` hold spring API, `receive_shot()`, Layer-5 siphon scoops. |
| `game/world/toys/*.tscn` (5 scenes) | Root changed from `Node3D` to `RigidBody3D` with fitted `CollisionShape3D`, custom low CoM where needed, preserving `Visual`, `Vfx`, `SiphonArea`. |
| `game/world/toys/{blazing_brazier,fuel_drum_toy,rubber_bumper_toy,cryo_tank_toy,spark_box_toy}.gd` | Individual physics toy reactions, fuses, weather rules, siphon payloads, and groups (`brazier_toy`, `fuel_drum_toy`, `rubber_toy`, `cryo_toy`, `spark_box_toy`). |
| `game/player/player.{tscn,gd}`, `game/player/climb.gd`, `game/ui/key_prompts.gd` | `collision_mask = 13`, walk-push impulse, context-sensitive `Ctrl` carry/drop + `KeyPrompts` `"Hold"`/`"Release"`, `ClimbController` edge-descend suppression, `RubberBumperToy` jump/landing bounce. |
| `game/world/surface.gd`, `game/player/siphon_sprayer.gd` | `Surface` returns `Mat.RUBBER` for `RubberBumperToy`; `SiphonSprayer._impact()` dispatches `toy.receive_shot()` + knockback without stamping voxels onto toys. |
| `game/player/exposure.gd`, `game/run/weather.gd` | Blizzard/Heatwave exposure checks for live lit `BlazingBrazier` and active `CryoTankToy`; `Weather._near_cryo()` toy exemption and Thunderstorm lightning charging `RubberBumperToy` (never `FuelDrumToy`). |
| `game/world/toy_props.gd` | Remove `CageCharge`/`loose_steel`/anchors; organic deterministic scatter across all non-skyline POIs with `MIN_SPACING = 4.0`, `REACTIVE_SAFE_DIST = 10.0`, footing-material exclusions, flatness check, and `85 m` proxies. |
| `tools/verify_toys_and_scatter.gd` | Single focused headless verification script run once after implementation covering multi-seed obstacle, scatter-safety, and toy-behavior invariants. |
| `docs/design-docs/{flooded_city_tower_gdd,archipelago-and-pois,elements-and-materials}.md` | Sync live GDD/POI/element docs to shipped physics toys, modular obstacles, and organic scatter. |

---

### Task 1: C++ Terrain Cleanup & Modular Voxel Obstacle Stamps

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h:70-145`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:2245-2280,2900-3860`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.h:68-78`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.cpp:100-150,195-210`
- Modify: `game/world/landmarks.gd:18-36`

**Interfaces:**
- Removes: `CityChallengeAnchor`, `CityTerrain::challenge_anchors`, `CityTerrain::place_challenges()`, `CityTerrainGenerator::get_challenge_anchors()`.
- Keeps: `CityChestSpot` (`pos`, `tier`, `buried`, `lock_mode` with `0=OPEN_AIR`, `1=BURIED_MOUND`, `2=ENCASED_VISIBLE`, `yaw`, `tilt_x`, `tilt_z`, `poi_index`), `CityTerrainGenerator::get_chest_spots()`, `CityTerrainGenerator::get_material(pos, cell = 0.5f)`.
- Produces: `CityTerrain::place_natural_obstacles()` stamping modular `LOOKOUT_TOWER`, `HOLLOW_SHELL`, and `ICE_MONOLITH` obstacles onto any non-skyline POI where `find_obstacle_spot()` succeeds, reserving their chest spots in `obstacle_chest_plans` before `place_pedestals()` and `place_chests()`.

- [ ] **Step 1: Clean up `city_terrain.h` and `terrain_resources.{h,cpp}`**
  - In `addons/dk_voxel/src/terrain/city_terrain.h`: delete `struct CityChallengeAnchor`, delete `std::vector<CityChallengeAnchor> challenge_anchors;`, rename `void place_challenges();` to `void place_natural_obstacles();`, and rename internal `ChallengeChestPlan` (if declared in header/cpp) to `ObstacleChestPlan { CityChestSpot spot; Vec3 footprint_center; float footprint_radius; }` (no `anchor_index`).
  - In `addons/dk_voxel/src/terrain/terrain_resources.h` and `.cpp`: remove `get_challenge_anchors()` declaration, `challenge_kind_name()` helper, definition, and `ClassDB::bind_method(D_METHOD("get_challenge_anchors"), ...)`. Keep `d["lock_mode"] = (int)s.lock_mode;` in `get_chest_spots()`.

- [ ] **Step 2: Implement `place_natural_obstacles()` in `addons/dk_voxel/src/terrain/city_terrain.cpp`**
  - Replace `place_challenges()` (and its call in `lay_out()`) with `place_natural_obstacles()`:
  - Define enum `ObstacleKind : uint8_t { LOOKOUT_TOWER, HOLLOW_SHELL, ICE_MONOLITH };`.
  - Implement one shared validator `find_obstacle_spot(poi, footprint_half, height, needs_front_open, out_pos, out_yaw)`:
    - Deterministically samples up to `64` candidate `(lx, lz)` positions inside `poi`'s local footprint (biased toward dry ground `y >= 1.5f` and avoiding within `14.5f` of any existing `obstacle_chest_plans`).
    - Evaluates surface `gy` with `macro_eval` / `is_sol_w` (scanning downward from `poi.bmax.y` to `1.5f`).
    - **3×3 footing support:** samples all 9 points `(dx, dz) ∈ {-footprint_half, 0, +footprint_half}²` in local yaw space; every point must have solid ground within `gy ± 0.6f` (and `>= 1.2f`).
    - **Full-volume headroom:** for all 9 points, samples `gy + 0.8f`, `gy + height * 0.5f`, and `gy + height + 1.0f`; all must be open air (`!is_sol_w`).
    - **Front-opening probe (`needs_front_open`):** tests 4 cardinal yaws (`poi.yaw + k * PI/2`, `k = 0..3`); requires open air at `2.5f` and `3.5f` ahead of the center at `gy + 1.2f` and `gy + 2.4f` (picking the yaw pointing most outward from `poi.center`).
  - Implement the 3 self-rooting stamp builders (each clears decorative scatter in its footprint, pushes its `CityProp` OBBs/braces into `poi.props`, expands `poi.bmin`/`poi.bmax` before `feature_ceiling`, and appends an `ObstacleChestPlan`):
    1. **`LOOKOUT_TOWER`** (`footprint_half = 1.25f`, `height = 5.8f`, `lock_mode = 0`): 4 `CITY_TIMBER` posts (`0.275 × 3.3 × 0.275` half-extents, extending `-0.8f` below `gy` up to `gy + 5.8f`), diagonal `CITY_OVERGROWTH` braces, `2.2 × 0.5 × 2.2` `CITY_TIMBER` top platform (`half = 1.1, 0.25, 1.1`), chest at `gy + 6.0f`.
    2. **`HOLLOW_SHELL`** (`footprint_half = 2.8f`, `height = 4.4f`, `needs_front_open = true`, `lock_mode = 0`): `5.6 × 5.2 × 5.6 m` `CITY_CONCRETE` or `CITY_BRICK` outer shell rooted `-0.8f` below `gy` (`half = 2.8, 2.6, 2.8` centered at `gy + 1.8f`), subtractive interior carve (`half = 2.0, 1.75, 2.0` centered at `gy + 2.05f`), **two open subtractive roof skylights ("eye holes")** (`half = 0.8, 0.8, 0.8` at local `(-1.05, +4.0, 0.0)` and `(+1.05, +4.0, 0.0)`), subtractive front doorway carve (`half = 1.4, 1.4, 0.8` at front face `+Z` `+2.5f`) filled with a `CITY_GLASS` pane (`half = 1.4, 1.4, 0.2` at `+2.6f`), chest resting on interior floor at `gy + 0.35f`.
    3. **`ICE_MONOLITH`** (`footprint_half = 1.45f`, `height = 2.8f`, `lock_mode = 2`): rooted `-0.6f` below `gy`, main `CITY_ICE` block (`half = 1.4, 1.7, 1.4` at `gy + 1.1f`) plus one yaw-rotated `35°` overlapping `CITY_ICE` shoulder block (`half = 1.15, 1.25, 1.15` at `gy + 0.9f`) for a craggy glacier silhouette, chest at `gy + 0.05f` (`lock_mode = 2`).
  - **Cross-POI weighted rolling:** For every non-skyline POI (identify anchor island as closest `ISLAND` to origin):
    - Roll whether this POI gets an obstacle: guaranteed on anchor island and `WALL`; `70%` chance (`hash % 10 < 7`) on other POIs.
    - Roll initial `ObstacleKind` using spec §5.1 regional weights (`ISLAND`: 45/35/20, `RUIN_CLUSTER`: 30/50/20, `SHIP`: 40/25/35, `WALL`: 20/30/50, `FLOATING_ISLAND`: 35/40/25, `SPIRE`: 20/35/45 for `LOOKOUT_TOWER`/`HOLLOW_SHELL`/`ICE_MONOLITH`).
    - If `find_obstacle_spot()` fails for the rolled kind, try remaining kinds in ascending footprint order (`LOOKOUT_TOWER` → `ICE_MONOLITH` → `HOLLOW_SHELL`) before skipping cleanly.

- [ ] **Step 3: Restore `ISLAND` pedestals & simplify `place_chests()` and `landmarks.gd`**
  - In `CityTerrain::place_pedestals()`: restore `const bool low = poi.kind == CityPOI::ISLAND || poi.kind == CityPOI::RUIN_CLUSTER;`, replace `challenge_chest_plans`/`challenge_anchors` distance checks with checking `obstacle_chest_plans` (`dist < footprint_radius + 3.0f`).
  - In `CityTerrain::place_chests()`: reserve `obstacle_chest_plans` spots (no `challenge_anchors` back-link), then run standard visible/buried placement unchanged.
  - In `game/world/landmarks.gd`: remove the `get_challenge_anchors()` / `steam_shaft` loop in `Landmarks.deal()`, placing every landmark (including Ship `boiler`) via `_stand(g, e.aabb)`.

- [ ] **Step 4: Build C++ GDExtension & verify compilation**
  - Run: `./tools/build.sh`
  - Expected: Clean exit code `0`, `dk_voxel` library and `selftest.cpp` compile with zero errors.

- [ ] **Step 5: Commit**
  ```bash
  git add addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp \
          addons/dk_voxel/src/terrain/terrain_resources.h addons/dk_voxel/src/terrain/terrain_resources.cpp \
          game/world/landmarks.gd
  git commit -m "feat(terrain): replace contrived POI challenges with modular voxel obstacle stamps"
  ```

---

### Task 2: `Bodies`/`SeaIce` Exclude Support & `ToyProp` `RigidBody3D` Base + 5 `.tscn` Scenes

**Files:**
- Modify: `game/world/bodies.gd:65-145`
- Modify: `game/world/sea_ice.gd:20-40`
- Modify: `game/world/toys/toy_prop.gd`
- Modify: `game/world/toys/blazing_brazier.tscn`
- Modify: `game/world/toys/fuel_drum_toy.tscn`
- Modify: `game/world/toys/rubber_bumper_toy.tscn`
- Modify: `game/world/toys/cryo_tank_toy.tscn`
- Modify: `game/world/toys/spark_box_toy.tscn`

**Interfaces:**
- Produces on `Bodies`: `spawn(at: Vector3, radius: float, material: int, exclude: Array[RID] = []) -> RigidBody3D` (threads `exclude` into `_spot()` and `_fits()` physics shape query).
- Produces on `SeaIce`: `crust(at: Vector3, exclude: Array[RID] = []) -> RigidBody3D`.
- Produces on `ToyProp extends RigidBody3D`:
  - Constants: `BODY_LAYER := 4`, `BODY_MASK := 15`, `SIPHON_LAYER := 16`.
  - Exports: `max_scoops`, `scoop_amount`, `toy_mass`, `buoyant`, `float_height`, `carry_offset`, `upright_torque`.
  - Methods: `setup(p_city, p_approach, p_proxy := false)`, `can_siphon() -> bool`, `siphon_scoop() -> Dictionary`, `is_held() -> bool`, `begin_hold(p: Player) -> void`, `step_hold(dt: float, cam: Camera3D, space: PhysicsDirectSpaceState3D) -> bool`, `end_hold(drop_vel: Vector3) -> void`, `receive_shot(mat: int, st: Dictionary, hit_pos: Vector3, hit_normal: Vector3, vel: Vector3, splash: bool) -> void`.
  - Protected hooks for subclasses: `_siphon_payload() -> Dictionary`, `_tick_live(dt: float) -> void`, `_on_submerged(depth: float, dt: float) -> void`, `_on_shot(mat: int, st: Dictionary, hit_pos: Vector3, vel: Vector3, splash: bool) -> void`, `_on_nearby_blast(center: Vector3, radius: float, dist: float) -> void`, `_on_impact_collision(speed: float) -> void`, `_find_weather() -> Weather`.

- [ ] **Step 1: Add `exclude: Array[RID] = []` to `Bodies.spawn()` and `SeaIce.crust()`**
  - In `game/world/bodies.gd`: add `exclude: Array[RID] = []` to `spawn()`, `_spot()`, and `_fits()`; assign `q.exclude = exclude` on the `PhysicsShapeQueryParameters3D` in `_fits()` so `CryoTankToy` never nudges its own Sea-Ice slab sideways.
  - In `game/world/sea_ice.gd`: add `exclude: Array[RID] = []` to `crust(at: Vector3, exclude: Array[RID] = []) -> RigidBody3D` and pass `exclude` through to `city.bodies.spawn(centre, RADIUS, Mat.ICE, exclude)`.

- [ ] **Step 2: Rewrite `game/world/toys/toy_prop.gd` as `RigidBody3D`**
  - Change `extends Node3D` to `extends RigidBody3D`; remove `_stamp_world()`, `_clear_world()`, `_uses_density_check()`, `_core_check_pos()`, and voxel density polling completely.
  - In `_apply_mode()`:
    - Run `_enforce_cel_materials(visual_root)` strictly on `Visual` (never touching the `RigidBody3D` root's `CollisionShape3D`).
    - If `proxy_mode`: set `freeze = true`, `collision_layer = 0`, `collision_mask = 0`, disable `siphon_area`, hide `vfx_root`, `set_physics_process(false)`.
    - If live: set `mass = toy_mass`, `collision_layer = BODY_LAYER`, `collision_mask = BODY_MASK`, `continuous_cd = true`, `contact_monitor = true`, `max_contacts_reported = 4`, `linear_damp = 0.35`, `angular_damp = 1.2`, apply a `PhysicsMaterial` (`friction = 0.85`, `bounce = 0.1`) so settled toys don't slowly slide down listed ship decks, enable `siphon_area` on `SIPHON_LAYER`, show `vfx_root`, connect `city.world.exploded` and `body_entered`, and initialize terrain-ready freeze state.
  - In `_physics_process(dt)`:
    - If `held_by != null`: skip terrain-ready freeze and buoyancy (driven by `step_hold()`), still run `_tick_live(dt)`.
    - Otherwise: poll `city.world.is_area_ready(AABB(global_position - Vector3(0.8, 1.2, 0.8), Vector3(1.6, 2.4, 1.6)), true)` every `0.2 s` when above `city.flood.level - 0.5`; freeze when unloaded, unfreeze when ready.
    - Flood check (`depth := city.flood.depth_at(global_position)`):
      - When `depth > 0.0` and `buoyant`: unfreeze, apply upward buoyancy force `mass * 24.0 * clampf(depth / maxf(float_height, 0.1), 0.0, 1.6)`, quadratic/linear water drag (`-linear_velocity * mass * 3.5`), and gentle upright restoring torque (`basis.y.cross(Vector3.UP) * mass * 6.0`).
      - When `depth > 0.0` and not `buoyant`: unfreeze, apply water drag (`-linear_velocity * mass * 2.2`), call `_on_submerged(depth, dt)`, and call `_deplete()` once `depth > 8.0`.
    - Run `_tick_live(dt)`.
  - Implement carry methods:
    - `begin_hold(p: Player)`: store `_holder = p`, `freeze = false`, `add_collision_exception_with(p)`, `gravity_scale = 0.0`, `linear_damp = 8.0`, `angular_damp = 10.0`.
    - `step_hold(dt: float, cam: Camera3D, space: PhysicsDirectSpaceState3D) -> bool`: compute `desired := cam.global_position + cam.global_basis * carry_offset`, raycast Layer `1` from `cam.global_position` to `desired` and clamp back `0.45 m` from any wall hit, return `false` (auto-release) if `global_position.distance_to(target) > 3.2`, else drive `linear_velocity = ((target - global_position) * 14.0).limit_length(18.0)` and align upright yaw toward camera flat forward (`angular_velocity` damping toward upright target basis).
    - `end_hold(drop_vel: Vector3)`: if `_holder != null` and `is_instance_valid(_holder)`, `remove_collision_exception_with(_holder)`; clear `_holder`, restore `gravity_scale = 1.0`, `linear_damp = 0.35`, `angular_damp = 1.2`, set `linear_velocity = drop_vel`.
  - Implement `receive_shot(...)`: wake body, apply knockback impulse (`vel.normalized() * minf(mass * 0.45, 8.0)`), and call `_on_shot(...)`.
  - Implement `_on_exploded(center, radius, _res)`: within `radius * Blast.REACH_SCALE`, apply outward+upward impulse (`minf(mass * 14.0, 350.0) * falloff`) and call `_on_nearby_blast(center, radius, dist)`.
  - In `_deplete()`: if `_holder != null`, notify `_holder` to release (`_holder.release_held_toy_if(self)`), disable collision and `siphon_area`, and `queue_free()`.

- [ ] **Step 3: Convert all 5 `.tscn` toy scenes to `RigidBody3D` with fitted `CollisionShape3D`s**
  - Update each scene root `type="Node3D"` → `type="RigidBody3D"` and add a root `CollisionShape3D` (keeping `Visual`, `Vfx`, `SiphonArea` intact):
    - `blazing_brazier.tscn`: `CylinderShape3D` (`radius = 0.44`, `height = 1.05`, centered `y = 0.525`), `center_of_mass_mode = 1`, `center_of_mass = Vector3(0, 0.22, 0)` (low CoM stays upright), `toy_mass = 18.0`, `buoyant = false`. Add a subtle `OmniLight3D` (`FlameLight` under `Vfx`, `light_color = Color(1.0, 0.62, 0.24)`, `light_energy = 1.4`, `omni_range = 6.0`, `shadow_enabled = false`).
    - `fuel_drum_toy.tscn`: `CylinderShape3D` (`radius = 0.38`, `height = 0.92`, centered `y = 0.46`), `toy_mass = 14.0`, `buoyant = true`, `float_height = 0.40`. Add a `FuseSparks` `GPUParticles3D` (`emitting = false`) under `Vfx` for the orange-white sizzle fuse telegraph.
    - `rubber_bumper_toy.tscn`: `BoxShape3D` (`size = Vector3(1.25, 0.32, 1.25)`, centered `y = 0.16`), `center_of_mass_mode = 1`, `center_of_mass = Vector3(0, 0.08, 0)`, `toy_mass = 16.0`, `max_scoops = 2`, `buoyant = true`, `float_height = 0.18`.
    - `cryo_tank_toy.tscn`: `CylinderShape3D` (`radius = 0.42`, `height = 1.10`, centered `y = 0.55`), `center_of_mass_mode = 1`, `center_of_mass = Vector3(0, 0.25, 0)`, `toy_mass = 15.0`, `buoyant = false`.
    - `spark_box_toy.tscn`: `BoxShape3D` (`size = Vector3(0.62, 0.72, 0.46)`, centered `y = 0.36`), `center_of_mass_mode = 1`, `center_of_mass = Vector3(0, 0.18, 0)`, `toy_mass = 14.0`, `buoyant = false`.

- [ ] **Step 4: Commit**
  ```bash
  git add game/world/bodies.gd game/world/sea_ice.gd game/world/toys/toy_prop.gd game/world/toys/*.tscn
  git commit -m "feat(toys): rebuild ToyProp and five toy scenes as non-voxelized RigidBody3D props"
  ```

---

### Task 3: Five Low-Poly Physics Toy Subclasses (Intentional Reactions & Weather Rules)

**Files:**
- Modify: `game/world/toys/blazing_brazier.gd`
- Modify: `game/world/toys/fuel_drum_toy.gd`
- Modify: `game/world/toys/rubber_bumper_toy.gd`
- Modify: `game/world/toys/cryo_tank_toy.gd`
- Modify: `game/world/toys/spark_box_toy.gd`

**Interfaces:**
- Produces groups & methods consumed by Task 4 (`Player`, `Exposure`, `Weather`) and sibling toys:
  - `BlazingBrazier` (group `&"brazier_toy"`): `var lit := true`, `is_lit() -> bool`, `try_relight() -> bool`.
  - `FuelDrumToy` (group `&"fuel_drum_toy"`): `ignite(fuse_seconds: float) -> void`, `is_fusing() -> bool`.
  - `RubberBumperToy` (group `&"rubber_toy"`): `const CHARGE_LIFE := 20.0`, `charge(duration := CHARGE_LIFE) -> void`, `is_charged() -> bool`.
  - `CryoTankToy` (group `&"cryo_toy"`): `is_active_cooling() -> bool`, `frost_burst(radius := 2.8) -> void`.
  - `SparkBoxToy` (group `&"spark_box_toy"`): active `2 Hz` toy/steel/water interactions.

- [ ] **Step 1: Implement `game/world/toys/blazing_brazier.gd`**
  - Add to group `&"brazier_toy"` when live (remove on proxy/deplete).
  - Track `lit := true`, `_squall_grace := 0.0` (`SQUALL_EXTINGUISH_S := 2.0`), `_prox_clock := 0.0` (`0.5 s` = `2 Hz`).
  - `_apply_lit_visuals()`: toggles `Vfx/Embers.emitting`, `Vfx/FlameLight.visible` (and modulates energy/particle emission during squall grace sputtering).
  - `can_siphon()` overrides base: requires `lit` (unlit brazier cannot give fire scoops until re-lit).
  - `_on_shot(mat, st, hit_pos, _vel, _splash)`:
    - Wet shot (`mat == Mat.WATER` or `wetness >= 0.5`): if `lit`, call `Geyser.erupt(city, global_position + Vector3.UP * 0.5, 1.0)` (stays lit).
    - Frost shot (`frost >= 0.4` or `temperature <= 0.0`): brief steam puff (`Geyser.erupt(city, global_position + Vector3.UP * 0.5, 0.35)`).
    - Fire/Hot (`temperature >= 200` or `fire_strength >= 0.3`) or Charge (`charge >= 0.3`): call `try_relight()`.
  - `try_relight() -> bool`: returns `false` if currently in an unsheltered Blizzard squall (`_in_unsheltered_blizzard_squall()`); otherwise sets `lit = true`, `_squall_grace = 0.0`, `_apply_lit_visuals()`, returns `true`.
  - `_on_submerged(depth, _dt)`: if `lit and depth > 0.35`, erupt `Geyser.erupt(city, global_position, 1.0)`, set `lit = false`, `_apply_lit_visuals()`.
  - `_tick_live(dt)`:
    - Blizzard squall check: if `lit` and `_in_unsheltered_blizzard_squall()`, increment `_squall_grace += dt` (dimming flame light proportionally); once `_squall_grace >= 2.0`, set `lit = false`, `_apply_lit_visuals()`. When sheltered or outside squall, decay `_squall_grace = maxf(_squall_grace - dt * 2.0, 0.0)`.
    - `2 Hz` proximity check (only while `lit`):
      - Any live `FuelDrumToy` in group `&"fuel_drum_toy"` within `1.8 m` → call `drum.ignite(0.8)`.
      - Sample 6 short probes around base (`±0.9 m` cardinal + `DOWN * 0.7 m`, `UP * 0.5 m`) via `city.world.raycast()`; ONLY if a hit material is in `[Mat.ICE, Mat.SNOW, Mat.TIMBER]`, stamp localized heat `city.world.add_element_sphere(hit.position, 0.85, {"temperature": 700.0, "fire_strength": 0.8}, 0.6, 20.0)`.

- [ ] **Step 2: Implement `game/world/toys/fuel_drum_toy.gd`**
  - Add to group `&"fuel_drum_toy"` when live.
  - Track `_fusing := false`, `_fuse_left := 0.0`, `_fuse_total := 0.6`, `_prox_clock := 0.0`.
  - `ignite(fuse_seconds: float)`: if already `_fusing`, shorten `_fuse_left = minf(_fuse_left, fuse_seconds)`; else set `_fusing = true`, `_fuse_left = fuse_seconds`, `_fuse_total = maxf(fuse_seconds, 0.1)`, enable `Vfx/FuseSparks.emitting = true`.
  - `_on_shot(mat, st, _hit_pos, _vel, _splash)`:
    - Charge (`charge >= 0.3`): `ignite(0.25)`.
    - Fire/Hot (`temperature >= 200.0` or `fire_strength >= 0.3`): `ignite(0.6)`.
  - `_on_nearby_blast(_center, _radius, _dist)`: `ignite(0.15)`.
  - `_tick_live(dt)`:
    - If `_fusing`: pulse emissive tint/scale slightly on `Visual` as `_fuse_left` counts down; when `_fuse_left <= 0.0`, call `_detonate()` (`var pos := global_position`, `_deplete()`, then `city.world.explode(pos, 4.5, 4, 700.0)`).
    - Else at `2 Hz`: if `city.world.get_chemistry(global_position + Vector3.DOWN * 0.2).get("burning", false)` is `true`, call `ignite(0.8)`.

- [ ] **Step 3: Implement `game/world/toys/rubber_bumper_toy.gd`**
  - Add to group `&"rubber_toy"` when live.
  - Remove `_orient()` tilt hack (its orientation now naturally follows resting terrain slope or flat ground as a `RigidBody3D`).
  - Track `_charge_left := 0.0`; `charge(duration := CHARGE_LIFE)` sets `_charge_left = maxf(_charge_left, duration)` and enables `Vfx/ChargedSparks.emitting = true`; `is_charged() -> bool` returns `_charge_left > 0.0`.
  - `_on_shot(_mat, st, _hit_pos, _vel, _splash)`: if `float(st.get(&"charge", st.get("charge", 0.0))) >= 0.3`, call `charge(CHARGE_LIFE)`.
  - `_tick_live(dt)`:
    - Count down `_charge_left = maxf(_charge_left - dt, 0.0)` and sync `ChargedSparks.emitting = _charge_left > 0.0`.
    - At `2 Hz`: if `float(city.world.get_chemistry(global_position + Vector3.DOWN * 0.3).get("charge", 0.0)) >= 0.3`, call `charge(CHARGE_LIFE)`.

- [ ] **Step 4: Implement `game/world/toys/cryo_tank_toy.gd`**
  - Add to group `&"cryo_toy"` when live.
  - Track `_ice_cd := 0.0`, `_cooling_paused := false`, `_weather_clock := 0.0`.
  - `is_active_cooling() -> bool`: returns `not depleted and not proxy_mode and not _cooling_paused`.
  - `frost_burst(radius := 2.8)`: stamps `city.world.add_element_sphere(global_position + Vector3.UP * 0.4, radius, {"frost": 1.0, "temperature": -40.0}, 2.0, 20.0)`.
  - `_on_shot(_mat, st, _hit_pos, _vel, _splash)`: if `temperature >= 200.0` or `fire_strength >= 0.3`, call `frost_burst(2.8)` and consume `1` scoop (`scoops_left -= 1`; `_deplete()` if `<= 0`).
  - `_on_nearby_blast(_center, _radius, _dist)` and `_on_impact_collision(speed)` (`speed > 10.0`): call `frost_burst(3.2)` and `_deplete()`.
  - `_on_submerged(depth, _dt)`: when `depth > 0.25 and _ice_cd <= 0.0 and scoops_left > 0`:
    - Call `var slab := city.sea_ice.crust(global_position, [get_rid()])`.
    - If `slab != null`: seat tank directly above the slab (`global_position = Vector3(slab.global_position.x, city.flood.level + SeaIce.HALF_THICK + 0.12, slab.global_position.z)`, zero downward velocity `linear_velocity.y = maxf(linear_velocity.y, 0.0)`), set `_ice_cd = 3.0`, decrement `scoops_left -= 1` (`_deplete()` if `<= 0`).
  - `_tick_live(dt)`:
    - Decrement `_ice_cd = maxf(_ice_cd - dt, 0.0)`.
    - At `2 Hz`: if weather has `heat_flare_active()`, check `city.world.raycast(global_position + Vector3.UP * 0.5, Vector3.UP, Weather.ROOF_CHECK_RAY).is_empty()`; set `_cooling_paused` to that sky-exposed boolean and dim `Vfx/ColdMist.emitting = not _cooling_paused`.

- [ ] **Step 5: Implement `game/world/toys/spark_box_toy.gd`**
  - Add to group `&"spark_box_toy"` when live.
  - Track `_prox_clock := 0.0`, `_water_shock_cd := 0.0`.
  - `_on_shot(mat, st, _hit_pos, _vel, _splash)`: if `mat == Mat.WATER` or `wetness >= 0.5`, stamp `city.world.add_element_sphere(global_position + Vector3.UP * 0.3, 2.2, {"charge": 1.0}, 0.8, 20.0)`.
  - `_on_submerged(depth, _dt)`: when `depth > 0.25 and depth < 3.0 and _water_shock_cd <= 0.0`: call `city.hazards.add(global_position, Mat.RUBBLE, {&"charge": 1.0}, 2.5)` and set `_water_shock_cd = 2.0`.
  - `_tick_live(dt)`:
    - Decrement `_water_shock_cd = maxf(_water_shock_cd - dt, 0.0)`.
    - At `2 Hz`:
      - Every live `RubberBumperToy` in group `&"rubber_toy"` within `2.2 m` → `pad.charge(RubberBumperToy.CHARGE_LIFE)`.
      - Every live `FuelDrumToy` in group `&"fuel_drum_toy"` within `1.5 m` → `drum.ignite(0.25)`.
      - Probe 6 directions (`±0.9 m` cardinal + `DOWN * 0.7 m`) via `city.world.raycast()`; ONLY if hit material is `Mat.STEEL` or `Mat.RUSTED_STEEL`, stamp `city.world.add_element_sphere(hit.position, 1.1, {"charge": 1.0}, 0.8, 20.0)`.

- [ ] **Step 6: Commit**
  ```bash
  git add game/world/toys/blazing_brazier.gd game/world/toys/fuel_drum_toy.gd \
          game/world/toys/rubber_bumper_toy.gd game/world/toys/cryo_tank_toy.gd \
          game/world/toys/spark_box_toy.gd
  git commit -m "feat(toys): implement physics toy reactions, fuses, and weather interactions"
  ```

---

### Task 4: Player Carry (`Ctrl`), Walk Push, Rubber Pad Bounce & Sprayer / Weather / Exposure Hooks

**Files:**
- Modify: `game/player/player.tscn:10-16`
- Modify: `game/player/player.gd:30-75,244-455`
- Modify: `game/player/climb.gd:252-260,388-398,1255-1265`
- Modify: `game/ui/key_prompts.gd:118-142`
- Modify: `game/world/surface.gd:8-58`
- Modify: `game/player/siphon_sprayer.gd:600-690`
- Modify: `game/player/exposure.gd:160-198`
- Modify: `game/run/weather.gd:368-390,565-610`

**Interfaces:**
- Consumes: `ToyProp` carry/shot API (Task 2), toy groups & `is_lit()`/`is_charged()`/`is_active_cooling()`/`charge()` (Task 3).
- Produces on `Player`: `var held_toy: ToyProp = null`, `nearest_carryable_toy() -> ToyProp`, `can_hold_toy() -> bool`, `release_held_toy_if(toy: ToyProp) -> void`.

- [ ] **Step 1: Update `player.tscn`, `surface.gd`, and `climb.gd`**
  - `game/player/player.tscn`: change `collision_mask = 9` to `collision_mask = 13` (`1 | 4 | 8`).
  - `game/world/surface.gd`: in both `read()` and `read_hit()`, right after `var f := city.bodies.fragment_of(part) if part else null`, add:
    ```gdscript
    if part is RubberBumperToy:
        out.material = Mat.RUBBER
        return out
    ```
  - `game/player/climb.gd`: in `can_edge_descend()` and `_try_edge_descend()`, return `false` when `_player != null and (_player.held_toy != null or _player.can_hold_toy())`.

- [ ] **Step 2: Add `Ctrl` carry, walk-push, and `RubberBumperToy` bounce to `player.gd` & `key_prompts.gd`**
  - In `game/player/player.gd`:
    - Add `const CARRY_REACH := 2.6`, `var held_toy: ToyProp = null`, `var _dive_was := false`.
    - Add `nearest_carryable_toy() -> ToyProp`: raycasts `camera.global_position` along `-camera.global_basis.z * CARRY_REACH` on mask `ToyProp.BODY_LAYER` (occluded by any closer Layer `1` terrain hit); returns collider if `ToyProp` and `not depleted and not proxy_mode`.
    - Add `can_hold_toy() -> bool`: returns `active and state == WALK and held_toy == null and nearest_carryable_toy() != null`.
    - Add `release_held_toy_if(toy: ToyProp)` and `_release_held_toy(gentle_nudge := true)` (calls `held_toy.end_hold(velocity + (_forward() * 1.2 if gentle_nudge else Vector3.ZERO))` and nulls `held_toy`).
    - In `_physics_process(dt)`:
      - Handle `dive` (`Ctrl`) hold state when `state == WALK`: pressing/holding while `held_toy == null` picks up `nearest_carryable_toy()`; while `held_toy != null`, if `not dive_held` or `not is_instance_valid(held_toy)` or `held_toy.depleted`, release; otherwise call `if not held_toy.step_hold(dt, camera, get_world_3d().direct_space_state): _release_held_toy(false)`.
      - Auto-release whenever `state != WALK` (`CLIMB`, `SWIM`, `DEAD`) or inside `die()`.
      - Pass `false, false` for `(siphon, spray)` into `sprayer.step()` while `held_toy != null` (hands occupied while carrying).
    - In `_walk(dt)`:
      - On jump when `under.get("collider") is RubberBumperToy`: if `(under.collider as RubberBumperToy).is_charged()`, launch `velocity = (under.collider as RubberBumperToy).global_basis.y.normalized() * CHARGED_RUBBER_JUMP` and emit `&"charged_rubber"`; else `velocity.y = maxf(velocity.y, RUBBER_JUMP)` and emit `&"rubber"`.
      - After `move_and_slide()`: for each slide collision against a live `ToyProp` (not `held_toy`) where `absf(col.get_normal().y) < 0.55`, apply capped horizontal push impulse (`-horiz_n * minf(horiz_speed * 2.2, 18.0) * dt * toy.mass`).
  - In `game/ui/key_prompts.gd`: register `&"toy_hold"` on `&"dive"` at priority `90` returning `"Release"` when `p.held_toy != null`, `"Hold"` when `p.can_hold_toy()`, else `""`.

- [ ] **Step 3: Wire `SiphonSprayer._impact()`, `Exposure`, and `Weather`**
  - `game/player/siphon_sprayer.gd`: in `_impact()`, right before `if col is RigidBody3D:`, handle `if col is ToyProp:` → call `(col as ToyProp).receive_shot(mat, st, hit.position, hit.normal, vel, splash)`; if not `splash and mat != Mat.WATER and not free`, call `_refund(mat, st, cost)` so solid blocks bounce/push toys without vanishing; return `&"body"`.
  - `game/player/exposure.gd`:
    - In `_fire_near(at, city)`: before voxel probes, check `get_tree().get_nodes_in_group(&"brazier_toy")` for any `BlazingBrazier` with `b.is_lit() and b.global_position.distance_to(at) <= FIRE_REACH` → return `true`.
    - In `_cold_near(at, city)`: before voxel probes, check `get_tree().get_nodes_in_group(&"cryo_toy")` for any `CryoTankToy` with `c.is_active_cooling() and c.global_position.distance_to(at) <= COLD_REACH` → return `true`.
  - `game/run/weather.gd`:
    - In `_near_cryo(at)`: also check `get_tree().get_nodes_in_group(&"cryo_toy")` for any `CryoTankToy` with `c.is_active_cooling() and c.global_position.distance_to(at) <= FLARE_RADIUS + 3.0` → return `true`.
    - In `_resolve_strike(at, hit)`: after resolving terrain strike (and never touching `FuelDrumToy`), check `get_tree().get_nodes_in_group(&"rubber_toy")` for any `RubberBumperToy` within `PULSE_REACH` of `spot` and call `pad.charge(RubberBumperToy.CHARGE_LIFE)`.

- [ ] **Step 4: Commit**
  ```bash
  git add game/player/player.tscn game/player/player.gd game/player/climb.gd \
          game/ui/key_prompts.gd game/world/surface.gd game/player/siphon_sprayer.gd \
          game/player/exposure.gd game/run/weather.gd
  git commit -m "feat(player,weather): add Ctrl toy carry, walk push, sprayer hooks, and weather integration"
  ```

---

### Task 5: Organic Safe POI Toy Scatter (`game/world/toy_props.gd`)

**Files:**
- Modify: `game/world/toy_props.gd`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_pois()`, `get_chest_spots()`, `is_solid()`, `get_material()`, `Landmarks.deal(g)`.
- Produces: `ToyProps.deal(g: CityTerrainGenerator) -> Array[Dictionary]` (`[{kind: StringName, at: Vector3, approach: Vector3}]`) plus static helper constants (`MIN_SPACING := 4.0`, `CHEST_SPACING := 2.5`, `REACTIVE_SAFE_DIST := 10.0`, `MATERIAL_PROBE_RADIUS := 1.5`, `FLAT_RADIUS := 0.55`, `FLAT_MAX_DELTA := 0.45`) and `static func is_footing_safe_for(g: CityTerrainGenerator, kind: StringName, p: Vector3) -> bool` (reused by Task 6's verification script).

- [ ] **Step 1: Replace `game/world/toy_props.gd` with clean organic scatter**
  - Delete `class CageCharge`, `_bodies`, `&"cage_charge"`, `&"loose_steel"`, and all `get_challenge_anchors()` code.
  - Define exact per-archetype budgets and weighted pools from Spec §5.5 (`ISLAND`: 2–3, `SHIP`: 3–4, `RUIN_CLUSTER`: 2–3, `WALL`: 2–3, `FLOATING_ISLAND`: 2–3, `SPIRE`: 3–4) and the Anchor Island guaranteed safe trio (`[&"brazier", &"rubber_pad", &"fuel_drum"]`).
  - Precompute exclusion lists from `Landmarks.deal(g)` (all `boiler`, `embers`, `mast` positions as hot/charged hazards) and `g.get_chest_spots()` (all chest positions for `CHEST_SPACING = 2.5 m`).
  - Implement `static func is_footing_safe_for(g: CityTerrainGenerator, kind: StringName, p: Vector3) -> bool`:
    - Samples `g.get_material(probe, 0.5)` at `p + Vector3.DOWN * 0.25`, `p + Vector3.UP * 0.25`, and 8 horizontal ring points around `p` at `r = 1.5 m` (at `y - 0.25` and `y + 0.5`):
      - `&"spark_box"`: rejects if any sample is `Mat.STEEL` or `Mat.RUSTED_STEEL`.
      - `&"brazier"`: rejects if any sample is in `[Mat.TIMBER, Mat.OVERGROWTH, Mat.FOLIAGE, Mat.CHAR, Mat.FUEL, Mat.ICE, Mat.SNOW, Mat.PERMAFROST]`.
      - `&"fuel_drum"`: rejects if any sample is `Mat.CHAR` or `Mat.FUEL`.
  - Implement `_find_flat_footing(g, poi, rng, kind, placed, chests, landmarks, y_band_lo, y_band_hi) -> Vector3`:
    - Scans up to `48` deterministic candidate `(x, z)` points inside `poi.aabb` (shrunk `1.5 m` inward horizontally), finding the highest solid surface in `[maxf(y_band_lo, 1.2), y_band_hi]` with clear headroom (`!g.is_solid(p + Vector3.UP * 0.7)` and `!g.is_solid(p + Vector3.UP * 1.4)`).
    - **Flatness check:** probes 4 cardinal neighbors at `r = 0.55 m`; every neighbor must have a solid surface within `p.y ± 0.45 m`.
    - **Spacing & reactive checks:** `>= 4.0 m` horizontal from all `placed` toys; `>= 2.5 m` 3D from all `chests`; if `kind == &"fuel_drum"`, `>= 10.0 m` 3D from all placed `brazier`/`spark_box` and all `landmarks`; if `kind == &"brazier"` or `&"spark_box"`, `>= 10.0 m` 3D from all placed `fuel_drum`; and `is_footing_safe_for(g, kind, p)` must be `true`.
  - **Safe fallback for steel-heavy POIs (Review Focus #1):** if a rolled `&"spark_box"` (or `&"brazier"`) cannot find a material-safe flat footing on that POI, retry with safe fallback kinds (`&"rubber_pad"`, `&"cryo_tank"`) before skipping cleanly—never forcing an unsafe placement!
  - In `_spawn(e)` and `lay()`: instantiate `SCENES[kind]` directly without `tilt_deg` (`RubberBumperToy` sits naturally on terrain), keeping `~85 m` distant proxies intact.

- [ ] **Step 2: Commit**
  ```bash
  git add game/world/toy_props.gd
  git commit -m "feat(world): replace anchor toy recipes with safe organic POI scatter"
  ```

---

### Task 6: Design Docs Sync & Focused Invariant Verification

**Files:**
- Modify: `docs/design-docs/flooded_city_tower_gdd.md`
- Modify: `docs/design-docs/archipelago-and-pois.md`
- Modify: `docs/design-docs/elements-and-materials.md`
- Create: `tools/verify_toys_and_scatter.gd`

**Interfaces:**
- Verifies all Review Focus items (#1–#5) and all spec invariants in one fast headless Godot run.

- [ ] **Step 1: Sync design docs**
  - Update `docs/design-docs/archipelago-and-pois.md` (§4, §5, §6), `docs/design-docs/elements-and-materials.md`, and `docs/design-docs/flooded_city_tower_gdd.md` to document the 3 POI-agnostic modular voxel obstacles (`LOOKOUT_TOWER`, `HOLLOW_SHELL`, `ICE_MONOLITH`), the 5 carryable (`Ctrl`) low-poly `RigidBody3D` toys with weather rules, and the safe organic POI scatter.

- [ ] **Step 2: Write focused verification script `tools/verify_toys_and_scatter.gd`**
  - Headless `SceneTree` script that runs once across 5 seeds (`[1, 7, 42, 108, 999]`) and asserts:
    1. `CityTerrainGenerator` no longer exposes `get_challenge_anchors`.
    2. Across all 5 seeds: every POI keeps full chest quotas (`VISIBLE_MIN_SPACING >= 13.9 m`), `ICE_MONOLITH` spots (`lock_mode == 2`) are encased in solid `Mat.ICE`, and modular obstacles occur across multiple POI archetypes (not locked to a single POI type).
    3. Across all 5 seeds: `ToyProps.deal(g)` produces zero pairs closer than `MIN_SPACING` (`4.0 m`), zero `fuel_drum` within `10.0 m` of any `brazier`/`spark_box`/`Landmark`, zero `is_footing_safe_for()` violations (specifically zero `spark_box` on steel and zero `brazier` on timber/ice/snow/overgrowth), and Anchor Island always gets its safe 3-toy set (`brazier`, `rubber_pad`, `fuel_drum` `>= 10 m` apart).
    4. Instantiates all 5 toy `.tscn` scenes: verifies each is a `RigidBody3D` (`ToyProp`), has a root `CollisionShape3D`, Layer-5 `SiphonArea`, `Visual`, and `Vfx`; verifies proxy mode sets `freeze == true` and `collision_layer == 0`; verifies `BlazingBrazier` refuses fire siphon when `lit == false`; verifies `FuelDrumToy` starts inert (`not is_fusing()`) and fuses cleanly on `ignite(0.6)`; verifies `RubberBumperToy` reports `Mat.RUBBER` via `Surface.read()` and charges via `charge()`.

- [ ] **Step 3: Run focused verification once**
  - Run: `godot --headless --path . --script res://tools/verify_toys_and_scatter.gd`
  - Expected: Prints `ALL CHECKS PASSED` and exits with code `0` (zero errors or assertion failures).

- [ ] **Step 4: Commit**
  ```bash
  git add docs/design-docs/flooded_city_tower_gdd.md docs/design-docs/archipelago-and-pois.md \
          docs/design-docs/elements-and-materials.md tools/verify_toys_and_scatter.gd
  git commit -m "docs,test: sync design docs and add focused toy/scatter invariant verification"
  ```
