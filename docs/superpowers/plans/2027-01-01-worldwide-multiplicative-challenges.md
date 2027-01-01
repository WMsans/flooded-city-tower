# Worldwide Multiplicative Challenges, Hazard Toys & PEAK Climbing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Transform *Flooded City Tower* into a whole-world static multiplicative sandbox by tightening climbing to *PEAK* single-pitch reach (`~9 m`), replacing the 3 weak POI stamps with 24 composable C++ SDF primitives (including *DK Bananza*-style multi-shell/vein/disk/cutaway/chute structures and 4 Open-Ocean structures), adding C++ edit-driven `< 0.10` cross-section collapse, shipping 13 harsh dual-purpose static hazards/obstacles plus contact bite on all 9 existing toys, and streaming independent scatter across POIs, `SKYLINE` mountains, and Open Ocean.

**Architecture:** Approach 1 from the spec—bake all 24 voxel primitives into `dk_voxel`'s C++ SDF generator (`CityTerrain`) for zero-pop-in far LOD across POIs and a unified `30 m` `(gx, gz)` `SKYLINE` + Open-Ocean grid; add edit-driven `< 0.10` cross-section collapse in `VoxelWorld` emitting `terrain_detached` to `Bodies`; expose deterministic `get_tile_sites(gx, gz)` / `get_poi_sites()` queries consumed by a `~120 m` rolling tile-window streamer across `Pickups`, `ToyProps`, and a new `WorldHazards` manager.

**Tech Stack:** Godot 4.8 (Forward Plus, Jolt Physics, GDScript), `dk_voxel` C++ GDExtension (`scons` via `./tools/build.sh`).

**Spec:** [docs/superpowers/specs/2026-12-31-worldwide-multiplicative-challenges-design.md](file:///home/jeremy/Development/Godot/flooded-city-tower/docs/superpowers/specs/2026-12-31-worldwide-multiplicative-challenges-design.md)

## Global Constraints

- **Testing discipline (`AGENTS.md` — mandatory override):** Do **not** run tests before implementing or run full test suites after every small step. Only write and run focused verification scripts directly covering changed logic once the whole plan's implementation is in place (Task 9); during C++ tasks, run only `./tools/build.sh` to verify compilation.
- **Static world only:** Zero moving-on-their-own obstacles, zero cycling timers, zero water/swimming puzzle gimmicks, zero cooking, zero sonar/discovery gimmicks.
- **Hardness & geometry invariants:** Zero `Foundation` (`hardness = 255`) walls on challenge structures; sealed vault outer shells use **`H4 Rusted Steel` / `H5 Steel`** (leave `game/materials/city_materials.tres` rock chemistry untouched); all peek-slots, grates, and roof eye-sockets are strictly **`<= 0.45 m`** wide/tall (`< 0.70 m` player capsule).
- **Climbing baseline:** `OVERHANG_MIN_Y = -0.70` stays unchanged; `grip` stays strictly independent of `effective_health()` / `Exposure`.
- **Magnet heist bypass:** Solid walls block pressing `E` (`Player.nearest_interactable()` LOS check), while open `<= 0.45 m` peek-slots and `Electrified Steel Grate` bar gaps allow LOS `E` looting once a chest is Magnet-pulled flush inside the opening.
- **Opening preservation:** Starter Pier (`Bloody Burn` on `y = 3.0` plinth) and closest Anchor Sunken Island's 1 accessible `Intake` chest + `ANCHOR_TRIO` stay preserved; everything else across POIs, `SKYLINE`, and Open Ocean is independent unguaranteed scatter with `REACTIVE_SAFE_DIST = 6.0 m` anti-self-detonation hygiene only.
- **Visual/style rules:** Cel-shaded low-poly procedural meshes (`_enforce_cel_materials`), no artificial glowing beacons, distant proxies sleep (`set_physics_process(false)`).

## Review Focus

1. **Tile eviction & re-entry persistence:** Leaving a `SKYLINE` or Open-Ocean tile past `165 m` and re-entering must never respawn an opened chest, a collapsed structure's `VoxelWorld` collapsible entry, or a cleared hazard (`Spiky Thorn Vines`, `Lava Pool`, `Brittle Slab`, `Pressure Tank`), and must never leak duplicate collapsibles. *(Pinned in Task 9: `verify_worldwide_challenges.gd`)*
2. **Solid-wall `E` occlusion vs. peek-slot / grate Magnet heist:** A chest pulled flush against a `1.0 m` solid steel wall must reject `E`, whereas a chest pulled up to a `0.40 m` peek-slot or `Electrified Steel Grate` must stop cleanly inside the bars (never clipping through) and accept `E` through the gap. *(Pinned in Task 9: `verify_peak_climb_and_collapse.gd`)*
3. **1-voxel SDF splinter survival on cross-section collapse:** Cutting/burning `>= 90%` of a `STILT_PLATFORM` stilt span or `FELLING_MAST` base while leaving 1–2 stray edge voxels must still snap cleanly, erase the lingering cut-band splinters, detach the upper volume, and never trigger false collapse on `FLOATING_ISLAND`s. *(Pinned in Task 9: `verify_peak_climb_and_collapse.gd`)*
4. **Zero spawn-time self-detonation across all 3 domains:** Independent scatter across POIs, `SKYLINE`, and Open Ocean must survive a live physics soak with zero unintended explosions or fires before player input. *(Pinned in Task 9: `verify_worldwide_challenges.gd`)*
5. **Non-carryable heavy toys & safe carried-toy handling:** Attempting to pick up `HeavySteelCapToy` (`carryable = false`) must fail cleanly without wedging player carry state, and holding a lit `BlazingBrazier` or live `SparkBoxToy` at `carry_offset` must never self-burn or self-shock the holder. *(Pinned in Task 9: `verify_hazards_and_chemistry.gd`)*

---

## File Map

| Area | Files Created / Modified | Responsibility |
|---|---|---|
| C++ Collapse & Detachment | Modify: `addons/dk_voxel/src/core/voxel_world_state.h`, `voxel_world.h`, `voxel_world.cpp`; `game/world/bodies.gd` | `register_collapsible` / `unregister_collapsible` / `clear_collapsibles`, edit-driven 3-slice `< 0.10` check, `terrain_detached` signal, `Bodies` fragment wrapping + slender-column topple torque |
| Climbing, Magnet, Carry & Interaction | Modify: `game/player/climb.gd`, `game/player/player.gd`, `game/world/pickup.gd`, `game/world/toys/toy_prop.gd`, `game/behaviours/magnet.gd`, `game/player/siphon_sprayer.gd` | *PEAK* climbing tuning, solid-wall `E` LOS vs. peek-slot bypass, wider chest pull sweep, `ToyProp.carryable`/`magnetic`, `Magnet` pulling magnetic toys, sprayer splashing `WorldHazard`s |
| C++ 24 Voxel Primitives & Tile Grid | Create: `addons/dk_voxel/src/terrain/city_obstacles.inl`; Modify: `city_terrain.h`, `city_terrain.cpp`, `terrain_resources.h`, `terrain_resources.cpp` | 24 SDF stamps (POIs, `SKYLINE`, Open Ocean), typed `SiteAnchor` emission, unified `30 m` `(gx, gz)` grid, `get_tile_sites(gx, gz)` & `get_poi_sites()` |
| Hazard Base & Existing Toy Bite | Create: `game/world/hazards/world_hazard.gd`; Modify: `game/world/toys/blazing_brazier.gd`, `spark_box_toy.gd`, `cryo_tank_toy.gd`, `fuel_drum_toy.gd`, `campfire_toy.tscn`, `ship_boiler_toy.tscn`, `heavy_battery_toy.tscn`, `ice_core_toy.tscn` | Shared `WorldHazard` proxy/live/chemistry/siphon base + `4 Hz` contact burn/shock/chill bite & `magnetic = true` on existing metallic toys |
| 13 Harsh Static Hazards & Toys | Create: `game/world/hazards/{thorn_vines,lava_pool,arc_pylon,cryo_vent,oil_seep,steam_leak,brittle_slab,electrified_grate,suspended_load,balance_beam}_hazard.gd` + `game/world/toys/{wind_fan,heavy_steel_cap,pressure_tank}_toy.gd` | All 13 dual-purpose static hazards/obstacles with cel-shaded procedural visuals & full elemental/physics exploit matrices |
| Rolling Tile-Window Streaming | Create: `game/world/world_hazards.gd`; Modify: `game/world/pickups.gd`, `game/world/toy_props.gd`, `game/world/city_world.gd`, `game/world/city_world.tscn` | `~120 m` rolling tile streaming (`165 m` hysteresis), persistent `_opened_ids`/`_cleared_ids`/`_depleted_ids`, `VoxelWorld` collapsible registration, `ChestLocator` integration |
| Focused Verification | Create: `tests/verify_worldwide_challenges.gd`, `tests/verify_peak_climb_and_collapse.gd`, `tests/verify_hazards_and_chemistry.gd` | Targeted headless verification of all spec invariants + all 5 Review Focus failure modes (run once after full implementation) |

---

### Task 1: C++ `VoxelWorld` Edit-Driven Cross-Section Collapse & `Bodies` Detachment Hook

**Files:**
- Modify: `addons/dk_voxel/src/core/voxel_world_state.h`
- Modify: `addons/dk_voxel/src/core/voxel_world.h`
- Modify: `addons/dk_voxel/src/core/voxel_world.cpp:417-476, 788-880, 1600-1725`
- Modify: `game/world/bodies.gd:26-45`

**Interfaces:**
- Consumes: Existing `VoxelWorld::tear_box`, `VoxelWorld::do_grid`, `VoxelWorld::do_edit`, `VoxelWorld::apply_chem_changes`, `Bodies.make`.
- Produces:
  - `VoxelWorld.register_collapsible(id: StringName, support_aabb: AABB, upper_aabb: AABB, threshold: float = 0.10) -> void`
  - `VoxelWorld.unregister_collapsible(id: StringName) -> void`
  - `VoxelWorld.clear_collapsibles() -> void`
  - Signal `VoxelWorld.terrain_detached(fragment: VoxelFragment, edit_center: Vector3, collapsible_id: StringName)`
  - `Bodies._on_terrain_detached(fragment: VoxelFragment, edit_center: Vector3, _collapsible_id: StringName) -> void`

- [ ] **Step 1: Add collapsible registry struct to `addons/dk_voxel/src/core/voxel_world_state.h`**

Add `struct CollapsibleZone { std::string id; godot::AABB support_aabb; godot::AABB upper_aabb; float threshold = 0.10f; };` and `std::vector<CollapsibleZone> collapsibles;` plus a re-entrancy guard `bool in_collapsible_tear = false;` inside `VoxelWorldState`.

- [ ] **Step 2: Declare and bind `VoxelWorld` collapsible API & `terrain_detached` signal in `voxel_world.h` / `voxel_world.cpp`**

Declare `register_collapsible`, `unregister_collapsible`, `clear_collapsibles`, and private `void check_collapsibles(const AABB &edited_aabb, const Vector3 &edit_center);` in `voxel_world.h`. Bind all three methods and `ADD_SIGNAL(MethodInfo("terrain_detached", PropertyInfo(Variant::OBJECT, "fragment", PROPERTY_HINT_RESOURCE_TYPE, "VoxelFragment"), PropertyInfo(Variant::VECTOR3, "edit_center"), PropertyInfo(Variant::STRING_NAME, "collapsible_id")))` in `VoxelWorld::_bind_methods()`. Clear `st->collapsibles` inside `VoxelWorld::reset()`.

- [ ] **Step 3: Implement `VoxelWorld::check_collapsibles()` and hook it into `do_edit()` and `apply_chem_changes()`**

Algorithm in `check_collapsibles(edited_aabb, edit_center)`:
1. Return early if `!st->vol || st->in_collapsible_tear || st->collapsibles.empty()`.
2. Set `st->in_collapsible_tear = true` (RAII/scope reset).
3. Convert `edited_aabb` and each `CollapsibleZone::support_aabb` to volume-local space via `gx().affine_inverse()`, skip zones whose `support_aabb` does not intersect `edited_aabb`.
4. For each intersecting zone, compute `inter = support_aabb.intersection(edited_aabb)`, and sample **3 horizontal slices** `y_cut` at voxel indices corresponding to `inter.position.y`, `inter.get_center().y`, and `inter.end.y` across `support_aabb`'s `(x0..x1, z0..z1)` grid:
   - Count `solid` voxels (`st->vol->get(x, y, z).d >= 128` and material != `st->water_id`) vs total footprint cells `W * D`.
   - If `float(solid) / float(W * D) < zone.threshold` (`0.10f` default):
     - Erase remaining `< 10%` splinter stubs on the cut band `[y_cut_world - cell, y_cut_world + cell]` across `support_aabb` via `do_edit(dkv::BOX, dkv::ERASE, ..., power = 255)`.
     - Compute `tear_aabb` = `zone.upper_aabb` clipped to `y >= y_cut_world + cell`. If `tear_aabb.has_volume()`, subdivide along axes exceeding `15.5 m` (respecting `tear_box`'s `half <= 8.0 m` limit), call `tear_box(Transform3D(Basis(), sub.get_center()), sub.size * 0.5f, 255)` for each sub-box, and emit `terrain_detached(frag, edit_center, StringName(zone.id.c_str()))` for each valid fragment returned.
     - Remove the triggered zone from `st->collapsibles`.
5. Call `check_collapsibles(edited, edited.get_center())` at the end of `do_edit()` when `m == dkv::ERASE && changed`, and at the end of `apply_chem_changes()` when voxels were removed (`!removed.is_empty()`).

- [ ] **Step 4: Connect `world.terrain_detached` in `game/world/bodies.gd`**

In `Bodies._ready()`, connect `world.terrain_detached.connect(_on_terrain_detached)`. Implement `_on_terrain_detached(fragment: VoxelFragment, edit_center: Vector3, _collapsible_id: StringName)`:
- Wrap via `var body := make(fragment)`. Return if null.
- Compute local mesh AABB extents from `fragment.get_mesh().get_aabb().size`. If tall and slender (`size.y > maxf(size.x, size.z) * 2.5`), compute horizontal vector away from `edit_center` (`dir = Vector3(body.global_position.x - edit_center.x, 0.0, body.global_position.z - edit_center.z)` falling back to `Vector3.RIGHT`), and apply a gentle topple angular velocity (`Vector3.UP.cross(dir.normalized()) * 1.4`) + slight outward linear nudge (`dir.normalized() * 1.2`) so undermined masts fall cleanly like felled trees.

- [ ] **Step 5: Compile `dk_voxel` and commit**

Run: `./tools/build.sh`
Expected: Exit 0, zero compile errors.
Commit:
```bash
git add addons/dk_voxel/src/core/voxel_world_state.h addons/dk_voxel/src/core/voxel_world.h addons/dk_voxel/src/core/voxel_world.cpp game/world/bodies.gd
git commit -m "feat(voxel,bodies): add DK Bananza edit-driven cross-section collapse"
```

---

### Task 2: *PEAK* Climbing Tightening, Solid-Wall `E` Occlusion, Magnet Toys & Hazard Splashes

**Files:**
- Modify: `game/player/climb.gd:16-80, 565-595`
- Modify: `game/player/player.gd:510-570`
- Modify: `game/world/pickup.gd:10-20, 290-324`
- Modify: `game/world/toys/toy_prop.gd:30-60, 175-240`
- Modify: `game/behaviours/magnet.gd:80-125`
- Modify: `game/player/siphon_sprayer.gd:720-745, 1025-1045`

**Interfaces:**
- Consumes: Existing `ClimbController`, `Player`, `Pickup`, `ToyProp`, `Magnet`, `SiphonSprayer`.
- Produces:
  - `ClimbController`: `CLIMB_DRAIN := 0.24`, `IDLE_HANG_DRAIN := 0.045`, overhang drain `1.0 .. 3.0×`, `OVERHANG_MIN_Y := -0.70` (unchanged), `grip` decoupled from `effective_health()`.
  - `ToyProp`: `@export var carryable := true`, `@export var magnetic := false` (registers in group `&"magnetic_toy"` when live & `magnetic`).
  - `ToyProp.splash_in_radius(...)`: also delivers `receive_shot(...)` to any `WorldHazard` collider in `ToyProp.BODY_LAYER | HAZARD_LAYER` (use `ToyProp.BODY_LAYER` bit 4 or dedicated `WorldHazard.HIT_LAYER := 32`, layer 6, included in `splash_in_radius` & direct shot raycast).
  - `Player.nearest_interactable()`: verifies unobstructed LOS from `camera.global_position` to chest target (`global_position + Vector3.UP * 0.45`) against terrain Layer 1 (`exclude` chest's own solid collider) so solid walls block `E` while open `<= 0.45 m` peek-slots & `Electrified Steel Grate` bar gaps pass LOS.

- [ ] **Step 1: Update `game/player/climb.gd` for *PEAK* Option B climbing**

In `game/player/climb.gd`:
- Set `const CLIMB_DRAIN := 0.24` (from `0.11`; gives `~9.0 m` dry continuous climb at `2.2 m/s`, `~10–11 m` with lunges).
- Add `const IDLE_HANG_DRAIN := 0.045`.
- Keep `const OVERHANG_MIN_Y := -0.70` unchanged.
- Change `angle_drain` (line ~567) from `* 0.8` to **`* 2.0`** (`1.0 .. 3.0×` at full overhang).
- In the non-glass/dry branches (lines ~572–586), when `not moving`, drain `grip = maxf(grip - IDLE_HANG_DRAIN * angle_drain * dt, 0.0)` instead of `0.0`.
- Keep `grip` refill strictly independent of `effective_health()`.

- [ ] **Step 2: Fix `Player.nearest_interactable()` LOS & `nearest_carryable_toy()` `carryable` gate in `game/player/player.gd`**

In `nearest_interactable()`:
- Before accepting candidate `p: Pickup` within `PICKUP_REACH`, cast a Layer-1 physics ray from `camera.global_position` to `p.global_position + Vector3.UP * 0.45` (excluding `[get_rid()]` and `p`'s child `StaticBody3D` RID if present). Skip `p` if the ray hits any solid wall/terrain between camera and chest. (Open `<= 0.45 m` peek-slots and `Electrified Steel Grate` bar gaps have no Layer-1 collider blocking the open slot, so LOS succeeds cleanly once the chest is Magnet-pulled near the gap!)
In `nearest_carryable_toy()`:
- Reject `prop` if `not prop.carryable`.

- [ ] **Step 3: Upgrade `Pickup` magnetic pull slide clearance in `game/world/pickup.gd`**

In `Pickup._physics_process()`:
- Change `WALL_RADIUS := 0.42` (chest width is `~0.84 m`), and replace the single horizontal center ray with a `SphereShape3D` (`radius = WALL_RADIUS`) `PhysicsShapeQueryParameters3D` motion/cast (or 3-ray horizontal fan at `0`, `±0.34 m` perpendicular to `dir`) against Layer `1 | 32` (terrain + `WorldHazard` grate frames) so a Magnet-pulled chest halts flush inside `<= 0.45 m` peek-slots and `Electrified Steel Grate`s without clipping through the bars.

- [ ] **Step 4: Add `carryable`, `magnetic`, and hazard-splash dispatch to `ToyProp`, `Magnet`, and `SiphonSprayer`**

- In `game/world/toys/toy_prop.gd`:
  - Add `@export var carryable := true` and `@export var magnetic := false`.
  - In `_apply_mode()` / `_deplete()`: add/remove group `&"magnetic_toy"` when `magnetic and not proxy_mode and not depleted`.
  - Update `ToyProp.splash_in_radius()` collision mask to `BODY_LAYER | 32` (layer 6 for anchored `WorldHazard`s) and call `col.receive_shot(...)` on any collider that has `has_method(&"receive_shot")` (covers both `ToyProp` and `WorldHazard`!).
- In `game/behaviours/magnet.gd`:
  - In `_find()`, also append every live, non-frozen `ToyProp` in group `&"magnetic_toy"` to `targets`.
- In `game/player/siphon_sprayer.gd`:
  - Include layer `32` in direct projectile hit checks and invoke `col.receive_shot(...)` on `WorldHazard` hits alongside `ToyProp`.

- [ ] **Step 5: Commit**

```bash
git add game/player/climb.gd game/player/player.gd game/world/pickup.gd game/world/toys/toy_prop.gd game/behaviours/magnet.gd game/player/siphon_sprayer.gd
git commit -m "feat(climb,magnet,player): tune PEAK climb drain, LOS chest interact, and magnetic toys"
```

---

### Task 3: C++ 24 Composable Voxel Architecture Primitives

**Files:**
- Create: `addons/dk_voxel/src/terrain/city_obstacles.inl`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:2950-3350`

**Interfaces:**
- Consumes: `CityPOI`, `CityProp`, `CityChestSpot`, `CityMaterial` (`CITY_STEEL`, `CITY_RUSTED_STEEL`, `CITY_CONCRETE`, `CITY_BRICK`, `CITY_GLASS`, `CITY_ICE`, `CITY_TIMBER`, `CITY_FUEL`, `CITY_SAND`, `CITY_RUBBLE`, `CITY_CLIFF_ROCK`, `CITY_ROCK`).
- Produces:
  - Structs in `city_terrain.h`:
    - `struct CityHazardSite { std::string id; Vec3 pos; Vec3 normal; float yaw; uint8_t slot; int poi_index; };` (`slot`: `0=den_interior, 1=pit_cap, 2=floor, 3=wall, 4=overhang, 5=bridge_gap, 6=ocean_deck`)
    - `struct CityToySite { std::string id; Vec3 pos; Vec3 approach; uint8_t slot; };` (`slot`: `0=open, 1=encased`)
    - `struct CityCollapsibleSite { std::string id; Vec3 support_min, support_max; Vec3 upper_min, upper_max; float threshold; };`
  - Enum `ObstacleKind` (24 values) in `city_obstacles.inl`:
    - Family 1 (6): `GRAND_SEAM_VAULT`, `OPEN_HAZARD_DEN`, `CONCENTRIC_MONOLITH`, `BOOM_VEIN_MONOLITH`, `DOUBLE_DECK_DROP`, `ENCASED_TOY_CRUST`
    - Family 2 (7): `TALL_OVERHUNG_SPIRE`, `SLICK_COLLAR_TOWER`, `CANTILEVER_UNDERSIDE`, `STILT_PLATFORM`, `FELLING_MAST`, `HOLLOW_SILO`, `EXTERIOR_BUTTRESS`
    - Family 3 (7): `HARD_DISK_COLUMN`, `TUNNELABLE_WALL`, `CHECKERBOARD_LATTICE`, `VERTICAL_DIG_SHAFT`, `CUTAWAY_ANTFARM`, `SUNKEN_CAPPED_PIT`, `ANGLED_CHUTE`
    - Family 4 (4): `OCEAN_HIGHWAY_PYLON`, `OCEAN_SEA_CAGE`, `OCEAN_CRANE_GANTRY`, `OCEAN_SEA_STACK`
  - Reusable builder helper `stamp_obstacle_primitive(CityPOI &poi, int poi_idx, ObstacleKind kind, const Vec3 &pos, float yaw, uint8_t tier, uint32_t h, const std::string &id_prefix, std::vector<CityChestSpot> &out_chests, std::vector<CityHazardSite> &out_hazards, std::vector<CityToySite> &out_toys, std::vector<CityCollapsibleSite> &out_collapsibles)`.

- [ ] **Step 1: Add anchor structs & storage vectors to `addons/dk_voxel/src/terrain/city_terrain.h`**

Add `CityHazardSite`, `CityToySite`, `CityCollapsibleSite` structs and member vectors `poi_hazard_sites`, `poi_toy_sites`, `poi_collapsibles` on `CityTerrain`. Keep `chest_spots` compatible with existing `get_chest_spots()`.

- [ ] **Step 2: Create `addons/dk_voxel/src/terrain/city_obstacles.inl` with all 24 SDF primitive builders**

Implement `obstacle_footprint_half(kind)`, `obstacle_height(kind)`, and `stamp_obstacle_primitive(...)` adhering strictly to every spec invariant:
- **Zero `CITY_FOUNDATION` anywhere.**
- **All peek-slots, grate gaps, and roof eye-sockets strictly `<= 0.45 m`** (using `0.40 m` clear opening width/height; verify box-edge arithmetic so two adjacent OBB walls leave exact `0.40 m` gap).
- **Sealed outer shells (`GRAND_SEAM_VAULT`, `OPEN_HAZARD_DEN`, `DOUBLE_DECK_DROP`, `SUNKEN_CAPPED_PIT`, `OCEAN_SEA_CAGE`):** use `CITY_RUSTED_STEEL` (`H4`) or `CITY_STEEL` (`H5`) with `>= 1.0 m` wall/roof thickness; reactive seams use `CITY_CONCRETE`/`CITY_BRICK` (`H3`), `CITY_GLASS` (`H2`), or `CITY_ICE` (`H2`).
- **`GRAND_SEAM_VAULT`:** `7.5–9.0 m` wide × `5.0–6.0 m` tall hall, two `0.40 m` vertical peek-slots, one `3.0 × 3.0 m` reactive breach face, rear chest (`lock_mode = 0`).
- **`OPEN_HAZARD_DEN`:** `6.5 × 5.0 × 6.5 m` dome/bunker, `2.6 × 2.8 m` front doorway, two `0.45 × 0.45 m` roof eye-sockets, emits `1–2` `den_interior` hazard anchors between entry and rear chest.
- **`CONCENTRIC_MONOLITH`:** `6.5 × 5.5 m` nested cube (`H2 Ice` outer → `H2 Glass` middle → `H3 Concrete` core) around `lock_mode = 2` chest.
- **`BOOM_VEIN_MONOLITH`:** `7.0 × 5.5 m` `CITY_RUSTED_STEEL` / `CITY_ROCK` monolith with continuous `1.2 m`-wide `CITY_FUEL` + `CITY_RUBBLE` vein from exterior face to inner chest chamber.
- **`STILT_PLATFORM`, `FELLING_MAST`, `HARD_DISK_COLUMN`:** emit exact `CityCollapsibleSite` (`support_min/max`, `upper_min/max`, `threshold = 0.10f`). `STILT_PLATFORM` upper deck stays `<= 6.0 × 6.0 m` on 4 `0.6 × 0.6 m` `CITY_TIMBER`/`CITY_CONCRETE` legs (`10–13 m` tall); `TALL_OVERHUNG_SPIRE` (`12–16 m`), `SLICK_COLLAR_TOWER` (`11–15 m`), `HOLLOW_SILO` (`10–13 m`), `CUTAWAY_ANTFARM` (`5.5 × 2.5 × 11 m` with `CITY_GLASS` front + `2.3 m` staggered risers).
- **`SUNKEN_CAPPED_PIT`:** `3.0 × 3.0 × 4.0 m` carved pit with `CITY_RUSTED_STEEL` liner + `pit_cap` hazard anchor flush on top (`HeavySteelCapToy`).
- **`ENCASED_TOY_CRUST`:** `2.8 m` `CITY_ICE` / `CITY_TIMBER` / `CITY_FUEL` shell emitting an `encased` toy anchor (no chest).
- **Family 4 Open-Ocean (`OCEAN_HIGHWAY_PYLON`, `OCEAN_SEA_CAGE`, `OCEAN_CRANE_GANTRY`, `OCEAN_SEA_STACK`):** rooted down to `y = -14 m` seabed and rising `8–16 m` above `y = 0`, emitting dry `ocean_deck` / `wall` / `overhang` hazard anchors, toy anchors, and `crate_mid`/`crate_high` chests.

- [ ] **Step 3: Upgrade `CityTerrain::place_natural_obstacles()` in `city_terrain.cpp` to stamp 1–3 primitives per POI**

Include `city_obstacles.inl` in `city_terrain.cpp`. Replace the old 3-stamp loop in `place_natural_obstacles()`:
- Small POIs (`ISLAND`, `RUIN_CLUSTER`): attempt `1–2` non-ocean primitives; large/high POIs (`SHIP`, `WALL`, `FLOATING_ISLAND`, `SPIRE`): attempt `2–3` primitives (min spacing `14.5 m` between footprints).
- **Anchor Island preservation:** On `anchor_idx`, keep the first visible `Intake` spot unobstructed (`place_chests()` places it open-air as today) and limit the anchor island to `1` challenging primitive on its far side so the player gets a 30-second kickstart *and* sees a real vault/perch right away.
- Also emit `1–3` ambient POI surface hazard anchors (`floor`, `wall`, `bridge_gap`, `overhang`) per non-anchor POI into `poi_hazard_sites`.

- [ ] **Step 4: Compile `dk_voxel` and commit**

Run: `./tools/build.sh`
Expected: Exit 0, zero compile errors.
Commit:
```bash
git add addons/dk_voxel/src/terrain/city_obstacles.inl addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp
git commit -m "feat(terrain): replace 3 weak POI stamps with 24 composable SDF primitives"
```

---

### Task 4: C++ Unified `(gx, gz)` Tile Grid (`SKYLINE` + Open Ocean) & `CityTerrainGenerator` Bindings

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:2440-2510`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.h`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.cpp`

**Interfaces:**
- Consumes: `stamp_obstacle_primitive(...)` from Task 3.
- Produces:
  - `CityTerrain::TileSites` struct + `CityTerrain::tile_sites(int gx, int gz) const -> TileSites` (pure, thread-safe, deterministic in `(seed, gx, gz)`).
  - GDScript-bound `CityTerrainGenerator.get_tile_sites(gx: int, gz: int) -> Dictionary` returning `{"tile": Vector2i, "domain": StringName, "chests": Array, "hazards": Array, "toys": Array, "collapsibles": Array}` (empty dict if tile has no sites).
  - GDScript-bound `CityTerrainGenerator.get_poi_sites() -> Dictionary` returning `{"hazards": Array, "toys": Array, "collapsibles": Array}`.
  - GDScript-bound `CityTerrainGenerator.get_tile_pitch() -> float` (returns `BLDG_PITCH = 30.0f` so GDScript never hardcodes pitch drift).

- [ ] **Step 1: Unify `CityTerrain::skyline()` and `CityTerrain::eval_tile(gx, gz)` in `city_terrain.cpp`**

Factor the per-cell `(gx, gz)` logic out of `CityTerrain::skyline(x0, z0, x1, z1, out)` into a single deterministic helper `eval_tile_cell(int gx, int gz, CityPOI *out_poi, TileSites *out_sites) const`:
- Skip if inside `BLDG_FROM` (`117 m`), inside `poi_margin` (`24 m`) of any `pois[]`, or inside a `24 m`-wide arrival lane along `starter_pier_yaw` from origin to the closest island.
- **`ridge >= 0.48` (`SKYLINE`):** build the leaning building `CityPOI` as today; if `hash3(gx, 9101, gz, seed) % 100 < 35`, stamp 1 compatible primitive from Families 1–3 onto its flat roof (`y = b.roof_y`) or outer wall flank (`EXTERIOR_BUTTRESS` / `CANTILEVER_UNDERSIDE`), recording any emitted chests/hazards/toys/collapsibles into `out_sites` with deterministic IDs `"tile_%d_%d_c%d"` / `"h%d"` / `"t%d"` / `"col%d"`. Independently roll `0–2` rooftop/wall hazard anchors + `0–2` utility toy anchors + sparse (`~20%`) standalone rooftop chest if no primitive chest was emitted.
- **`ridge < 0.48` (Open Ocean):** if `hash3(gx, 9203, gz, seed) % 100 < 14` and no neighbor within `±1` cell has a higher ocean hash priority (enforcing `>= 38 m` spacing), create an Open-Ocean `CityPOI` (`kind = CityPOI::SKYLINE`, macro SDF empty, props hold the stamped Family 4 primitive: `OCEAN_HIGHWAY_PYLON`, `OCEAN_SEA_CAGE`, `OCEAN_CRANE_GANTRY`, or `OCEAN_SEA_STACK`), and record its emitted chests/hazards/toys/collapsibles into `out_sites` (`domain = "ocean"`).
- `CityTerrain::skyline(...)` calls `eval_tile_cell(gx, gz, &b, nullptr)` (fast SDF path—zero site allocations); `CityTerrain::tile_sites(gx, gz)` calls `eval_tile_cell(gx, gz, &tmp, &sites)`.

- [ ] **Step 2: Bind `get_tile_sites`, `get_poi_sites`, and `get_tile_pitch` in `terrain_resources.h` / `terrain_resources.cpp`**

Expose all three methods on `CityTerrainGenerator` via `ClassDB::bind_method`, converting `CityChestSpot`, `CityHazardSite`, `CityToySite`, and `CityCollapsibleSite` to exact `Dictionary` schemas from Spec §5.4.

- [ ] **Step 3: Compile `dk_voxel` and commit**

Run: `./tools/build.sh`
Expected: Exit 0, zero compile errors.
Commit:
```bash
git add addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp addons/dk_voxel/src/terrain/terrain_resources.h addons/dk_voxel/src/terrain/terrain_resources.cpp
git commit -m "feat(terrain): unify SKYLINE and open-ocean tile scatter with get_tile_sites"
```

---

### Task 5: `WorldHazard` Base Class & Contact Bite Upgrade on All 9 Existing `ToyProp`s

**Files:**
- Create: `game/world/hazards/world_hazard.gd`
- Modify: `game/world/toys/toy_prop.gd`
- Modify: `game/world/toys/blazing_brazier.gd`
- Modify: `game/world/toys/spark_box_toy.gd`
- Modify: `game/world/toys/cryo_tank_toy.gd`
- Modify: `game/world/toys/fuel_drum_toy.gd`
- Modify: `game/world/toys/campfire_toy.tscn`, `ship_boiler_toy.tscn`, `heavy_battery_toy.tscn`, `ice_core_toy.tscn`

**Interfaces:**
- Consumes: `CityWorld`, `Player`, `ChemBody`, `Exposure`, `Surface`, `ToyProp` helpers (`chem_field`, `shot_oil`, `has_reactive_chemistry`, `_enforce_cel_materials`).
- Produces:
  - `class_name WorldHazard extends Node3D` (`const HIT_LAYER := 32`, `const PROXY_RANGE := 85.0`, `const PROXY_MARGIN := 15.0`, `signal cleared(site_id: StringName)`).
  - Virtual hooks on `WorldHazard`: `_build_visuals()`, `_tick_live(dt: float)`, `_on_shot(mat: int, st: Dictionary, hit_pos: Vector3, vel: Vector3, splash: bool)`, `_siphon_payload() -> Dictionary`.
  - Public methods on `WorldHazard`: `setup(p_city: CityWorld, p_site_id: StringName, p_normal: Vector3, p_yaw: float, p_proxy := false)`, `receive_shot(...)`, `can_siphon() -> bool`, `siphon_scoop() -> Dictionary`, `mark_cleared()`.
  - Contact bite on existing toys (`4 Hz` check, strictly skipped when `is_held()`!).

- [ ] **Step 1: Create `game/world/hazards/world_hazard.gd`**

Implement `WorldHazard` (`Node3D`):
- Manages `site_id: StringName`, `city: CityWorld`, `proxy_mode: bool`, `cleared_flag: bool`, `surface_normal: Vector3`, `max_scoops := -1` (unlimited for anchored area hazards, `0` when non-siphonable).
- Builds a procedural cel-shaded `Visual` root via `_build_visuals()`, applies `ToyProp._enforce_cel_materials` (make `_enforce_cel_materials` `static` on `ToyProp` so `WorldHazard` shares it cleanly without duplication!), sets `visibility_range_end = PROXY_RANGE` in proxy mode, disables `_physics_process` & hit/siphon areas in proxy mode.
- Adds `HitBody` (`StaticBody3D` or `Area3D` on `HIT_LAYER = 32`) so `SiphonSprayer` projectiles and `ToyProp.splash_in_radius()` hit `receive_shot()`, and optional `SiphonArea` on `ToyProp.SIPHON_LAYER = 16` when `max_scoops != 0`.
- `mark_cleared()` sets `cleared_flag = true`, disables collision/processing, emits `cleared.emit(site_id)`, and `queue_free()`s cleanly.
- Helper `_players_within(radius: float) -> Array[Player]` iterating `&"player"` group safely.

- [ ] **Step 2: Add contact bite & `magnetic = true` to existing `ToyProp`s**

- In `game/world/toys/toy_prop.gd`: make `_enforce_cel_materials(root: Node)` static; add helper `func _contact_players(radius: float) -> Array[Player]` (returns empty when `is_held()` or `proxy_mode` or `depleted`).
- In `game/world/toys/blazing_brazier.gd`: default `magnetic = true`; in `_tick_live(dt)` at `4 Hz` when `is_lit()` and `not is_held()`, for any player within `0.75 m` with `p.global_position.y >= global_position.y - 0.15`, deal `p.hurt(10.0 * 0.25)` and `p.chem.add(&"burning", 0.35)`. (Automatically applies to `CampfireToy` and `ShipBoilerToy` since they extend `BlazingBrazier`!)
- In `game/world/toys/spark_box_toy.gd`: default `magnetic = true`; in `_tick_live(dt)` at `4 Hz` when `not is_held()`, for any player within `0.85 m` (not standing on `Mat.RUBBER`, `1.5 s` per-player cooldown), deal `p.hurt(6.0)`, push outward `5.0 m/s`, and `p.chem.add(&"charged", 0.7)`. (Automatically applies to `HeavyBatteryToy`!)
- In `game/world/toys/cryo_tank_toy.gd`: in `_tick_live(dt)` at `4 Hz` when `is_active_cooling()` and `not is_held()`, for any player within `0.90 m`, add `p.chem.add(&"frozen", 0.15)` and `p.exposure.cold = minf(p.exposure.cold + 0.12 * 0.25, 1.0)`. (Automatically applies to `IceCoreToy`!)
- In `game/world/toys/fuel_drum_toy.gd`: default `magnetic = true`.

- [ ] **Step 3: Commit**

```bash
git add game/world/hazards/world_hazard.gd game/world/toys/
git commit -m "feat(hazards,toys): add WorldHazard base class and contact bite on existing toys"
```

---

### Task 6: Harsh Dual-Purpose Static Hazards — Batch 1 (6 Anchored Elemental & Area Hazards)

**Files:**
- Create: `game/world/hazards/thorn_vines_hazard.gd`
- Create: `game/world/hazards/lava_pool_hazard.gd`
- Create: `game/world/hazards/arc_pylon_hazard.gd`
- Create: `game/world/hazards/cryo_vent_hazard.gd`
- Create: `game/world/hazards/oil_seep_hazard.gd`
- Create: `game/world/hazards/steam_leak_hazard.gd`

**Interfaces:**
- Consumes: `WorldHazard` (Task 5), `CityWorld`, `VoxelWorld`, `Geyser`, `ChemBody`, `Exposure`, `Surface`, `Mat`, `ToyProp.splash_in_radius`.
- Produces: 6 self-contained `WorldHazard` subclasses (procedural cel-shaded low-poly visuals, no external `.glb` dependencies required) ready for `WorldHazards` instantiation.

- [ ] **Step 1: Implement `thorn_vines_hazard.gd` (`Spiky Thorn Vines`)**

- `class_name ThornVinesHazard extends WorldHazard`, `max_scoops = 0`, conforms to `surface_normal` (works on floors, doorways, and climbing walls!).
- Visuals: clustered dark-crimson/violet low-poly thorny stems & barb cones (`~2.4 × 1.1 × 2.4 m`).
- Live (`10 Hz`): players intersecting its `Area3D` take `12.0` burst Injury on entry (`1.0 s` cooldown) + `8.0 HP/s` while inside, `p.release_climb()`, and outward knockback (`6.5 m/s`).
- `_on_shot()` & ambient voxel-chemistry check (`2 Hz`):
  - Fire (`temp >= 250` or `fire >= 0.3`) or burning adjacent voxel → ignites for `0.6 s` (flashing ember glow) then burns cleanly to ash (`mark_cleared()`).
  - Frost (`frost >= 0.4` or `temp <= 0`) → enters `brittle = true` (pale icy tint); any subsequent shot, impact, or blast immediately shatters it (`mark_cleared()`).
  - Explosion (`city.world.exploded` within `radius + 1.5 m`) → shatters immediately (`mark_cleared()`).

- [ ] **Step 2: Implement `lava_pool_hazard.gd` (`Molten Slag / Lava Pool`)**

- `class_name LavaPoolHazard extends WorldHazard`, `max_scoops = -1` (unlimited high-heat siphon: `Mat.CHAR`, `{"temperature": 800.0, "fire_strength": 1.0}`).
- Visuals: `3.2 m` wide glowing molten magma disc rimmed with dark crust + warm `OmniLight3D`.
- Live (`4 Hz`):
  - Contact (`dist_xz < 1.6 m`, `abs(dy) < 0.8 m`): `18.0 HP/s` burn Injury + `p.chem.add(&"burning", 0.6)`.
  - Radiant zone (`dist < 4.5 m`): raises `p.exposure.heat = minf(p.exposure.heat + 0.14 * dt_step, 1.0)` (even in daylight!) + calls `p.check_vitality()`.
  - Nearby `FuelDrumToy` / `PressureTankToy` (`dist < 2.2 m`): ignites them; stamps `{"temperature": 550.0}` on adjacent `Glass`/`Concrete` rim (`2.2 m`) so players can Thermal-Shock nearby seams!
- `_on_shot()`: Water (`mat == Mat.WATER` or `wetness >= 0.5`) or Frost (`frost >= 0.4` or `temp <= 0.0`) **quenches** the pool: builds walkable `H3` `Mat.ROCK` crust via `city.world.build_cylinder(Transform3D(Basis(), global_position), 1.65, 0.45, Mat.ROCK, true)`, erupts a `1.4×` `Geyser.erupt(city, global_position + Vector3.UP * 0.6, 1.4)`, and calls `mark_cleared()`.

- [ ] **Step 3: Implement `arc_pylon_hazard.gd` (`High-Voltage Arc Pylon`)**

- `class_name ArcPylonHazard extends WorldHazard`, `max_scoops = -1` (unlimited Charge siphon: `Mat.RUBBLE`, `{"charge": 1.0}`).
- Visuals: `2.4 m` tall industrial copper/steel Tesla coil tower with cyan glowing rings.
- Live (`4 Hz`):
  - Players within `3.5 m` who are **not** standing on `Mat.RUBBER` (check `Surface.read` footing material & nearby `RubberBumperToy` within `1.2 m` under feet): `14.0` Injury + `11.0 m/s` radial knockback (`p.release_climb()`) + `p.chem.add(&"charged", 1.0)` (`1.2 s` per-player cooldown).
  - Energizes `RubberBumperToy` (`within 3.5 m`), nearby `Mat.STEEL`/`Mat.RUSTED_STEEL` voxels (`add_element_sphere` `charge: 1.0`), and ignites adjacent `FuelDrumToy` (`< 2.0 m`).

- [ ] **Step 4: Implement `cryo_vent_hazard.gd` (`Pressurized Cryo Vent`)**

- `class_name CryoVentHazard extends WorldHazard`, `max_scoops = -1` (unlimited Frost siphon: `Mat.ICE`, `{"temperature": -40.0, "frost": 1.0}`).
- Visuals: frosted metal vent pipe aligned along `surface_normal` + white venting mist cone (`4.0 m`).
- Live (`4 Hz`):
  - **Plug/cap check:** raycast `0.85 m` along vent axis against Layer 1 terrain (`city.world.raycast`)—if blocked by solid sprayed voxels, `plugged = true` (muffles plume & harm until unplugged!).
  - When unplugged: players in `4.0 m` cone take `10.0 HP/s` frostbite Injury + `p.exposure.cold += 0.16 * dt_step` + `p.chem.add(&"frozen", 0.35)`; stamps `{"temperature": -30.0, "frost": 0.9}` onto voxels along the cone (glazing nearby walls/ledges slick).
- `_on_shot()`: Fire (`temp >= 250` or `fire >= 0.3`) erupts a `Geyser.erupt(city, global_position + surface_normal * 0.8, 1.0)`.

- [ ] **Step 5: Implement `oil_seep_hazard.gd` (`Oil Seep / Tar Basin`) & `steam_leak_hazard.gd` (`Scalding Steam Leak`)**

- `oil_seep_hazard.gd` (`class_name OilSeepHazard extends WorldHazard`, `max_scoops = -1` Oil siphon: `Mat.FUEL`, `{"oil": 1.0}`):
  - `3.6 m` dark glossy slick basin. Live (`4 Hz`): players inside get `p.chem.add(&"oiled", 1.0)` and temporary horizontal speed damping (`velocity *= 0.55` while grounded inside) unless `frozen_inert == true`.
  - `_on_shot()`: Frost (`frost > 0.3`) sets `frozen_inert = true` (matte frosted crust, safe to walk across); Fire/Charge while `not frozen_inert` triggers `city.world.explode(global_position, 4.5, 4, 800.0)` and `mark_cleared()`.
- `steam_leak_hazard.gd` (`class_name SteamLeakHazard extends WorldHazard`, `max_scoops = 0`):
  - `4.5 m` directional steam jet along `surface_normal`. Plug check (`0.85 m` terrain raycast) muffles it when capped with sprayed voxels.
  - When active: players inside core (`radial_dist < 0.75 m`) take `12.0 HP/s` scald Injury (unless `p.chem.wet > 0.4` or outer rim `0.75..1.35 m`, which grants safe upward/axis `14.0 m/s` lift!).
  - `_on_shot()`: Frost (`frost >= 0.4` or `temp <= 0`) freezes nozzle shut (`world.build_sphere` `0.65 m` `Mat.ICE` plug) and calls `mark_cleared()`.

- [ ] **Step 6: Commit**

```bash
git add game/world/hazards/thorn_vines_hazard.gd game/world/hazards/lava_pool_hazard.gd game/world/hazards/arc_pylon_hazard.gd game/world/hazards/cryo_vent_hazard.gd game/world/hazards/oil_seep_hazard.gd game/world/hazards/steam_leak_hazard.gd
git commit -m "feat(hazards): add 6 anchored elemental and area hazards"
```

---

### Task 7: Harsh Dual-Purpose Static Hazards — Batch 2 (7 Physics, Grate, Strut & Balance Obstacles)

**Files:**
- Create: `game/world/toys/wind_fan_toy.gd`
- Create: `game/world/toys/heavy_steel_cap_toy.gd`
- Create: `game/world/toys/pressure_tank_toy.gd`
- Create: `game/world/hazards/brittle_slab_hazard.gd`
- Create: `game/world/hazards/electrified_grate_hazard.gd`
- Create: `game/world/hazards/suspended_load_hazard.gd`
- Create: `game/world/hazards/balance_beam_hazard.gd`

**Interfaces:**
- Consumes: `ToyProp` (Tasks 2 & 5), `WorldHazard` (Task 5), `WindCone` (`game/behaviours/wind.gd`), `Bodies`, `Magnet`, `VoxelFragment`.
- Produces: 3 new `ToyProp` subclasses (`WindFanToy`, `HeavySteelCapToy`, `PressureTankToy`) + 4 new `WorldHazard` subclasses (`BrittleSlabHazard`, `ElectrifiedGrateHazard`, `SuspendedLoadHazard`, `BalanceBeamHazard`).

- [ ] **Step 1: Implement `wind_fan_toy.gd` (`Industrial Wind Fan`)**

- `class_name WindFanToy extends ToyProp`: `toy_mass = 45.0`, `carryable = true`, `magnetic = true`, `max_scoops = 0`, `buoyant = false`.
- Builds procedural industrial steel shroud + rotating visual fan blades + child `WindCone` (`strength = 2600.0`, `length = 12.0`, `angle = 22.0`, `blowing = not proxy_mode and not is_held()`).
- In `_on_shot(mat, st, ...)`: temporarily loads shot chemistry into `wind_cone.carry` for `2.5 s` (e.g., Fire/Frost/Oil shot into the fan projects that chemistry `12–18 m` downwind via `WindCone._blow_voxels()`!).
- In `_tick_live(dt)`: pauses `wind_cone.blowing` while `is_held()` so carrying/aiming doesn't self-push; spins blades visually when active.

- [ ] **Step 2: Implement `heavy_steel_cap_toy.gd` (`Heavy Steel Pit-Cap / Plate Toy`) & `pressure_tank_toy.gd` (`Unstable Pressure Tank`)**

- `heavy_steel_cap_toy.gd` (`class_name HeavySteelCapToy extends ToyProp`):
  - `toy_mass = 120.0`, `carryable = false`, `magnetic = true`, `max_scoops = 0`, `buoyant = false`.
  - Procedural `2.6 × 0.35 × 2.6 m` riveted steel slab collider + cel mesh.
  - On high-speed collision (`impact_speed > 5.0 m/s`), calls `city.world.impact(pos, mass * impact_speed)` (so dropping/catapulting it onto `Glass`/`Ice` roofs shatters them!) and clears overlapping `ThornVinesHazard`s.
- `pressure_tank_toy.gd` (`class_name PressureTankToy extends ToyProp`):
  - `toy_mass = 18.0`, `carryable = true`, `magnetic = true`, `max_scoops = 2` (Fuel), `buoyant = true`.
  - Tracks `frosted_timer := 0.0`. While `frosted_timer <= 0.0`: detonates (`city.world.explode(global_position, 4.5, 4, 800.0)` + `_deplete()`) on any hard impact (`speed > 4.0 m/s`), sprinting player contact (`dist < 1.1 m` & `p.velocity.length() > 5.5`), Fire (`temp >= 200`), or Charge (`charge >= 0.3`).
  - `_on_shot()` with Frost (`frost > 0.3`) sets `frosted_timer = 15.0` (stabilized—safe to walk past or carry gently!).

- [ ] **Step 3: Implement `brittle_slab_hazard.gd` (`Reactive Brittle Floor Slab`) & `electrified_grate_hazard.gd` (`Electrified Steel Grate`)**

- `brittle_slab_hazard.gd` (`class_name BrittleSlabHazard extends WorldHazard`):
  - Static `2.5 × 0.25 × 2.5 m` cracked concrete slab (`StaticBody3D` Layer 1 + top weight `Area3D`).
  - Static until a `Player` or `RigidBody3D` (`mass >= 30.0`) touches the top; starts `0.6 s` crack shake (visual jitter). Before breaking, checks if sprayed solid voxels exist immediately under/on the slab (`world.get_density` reinforced check)—if reinforced, cancels break! Otherwise erases collider, spawns brief rubble debris, and calls `mark_cleared()`. Also breaks immediately on explosions/high-impulse hits.
- `electrified_grate_hazard.gd` (`class_name ElectrifiedGrateHazard extends WorldHazard`):
  - `3.0 × 2.6 m` frame built from narrow vertical steel bars with **`0.40 m` clear openings** between bars.
  - Collision: place narrow bar colliders on Layer 1 (blocking the `0.70 m` player capsule & `0.42 m` chest sweep while leaving real open `0.40 m` sightline gaps so `Player.nearest_interactable()` LOS raycast passes straight between bars for Option B Magnet heist!) + shock `Area3D`.
  - Live (`4 Hz`): while `discharge_timer <= 0.0`, uninsulated player contact (`not Mat.RUBBER` footing) deals `12.0` Injury + `9.0 m/s` knockback + `ChemBody.charged`.
  - Siphonable (`max_scoops = -1` Charge): each siphon scoop sets `discharge_timer = 6.0` (temporarily safe to touch!).

- [ ] **Step 4: Implement `suspended_load_hazard.gd` (`Suspended Timber-Strut Load`) & `balance_beam_hazard.gd` (`Weight-Tilting Balance Beam`)**

- `suspended_load_hazard.gd` (`class_name SuspendedLoadHazard extends WorldHazard`):
  - Overhead burnable/breakable `H2 Timber` strut (`world` or `HitBody` `HIT_LAYER = 32`) suspending an `80 kg` heavy steel/fuel crate `RigidBody3D` (`freeze = true`, `magnetic = true` while hanging).
  - `_on_shot()` with Fire/Oil/Charge/Blast (or siphoning the strut) severs the strut: unfreezes the `80 kg` crate under gravity! On landing (`impact_speed > 4.0 m/s`), calls `city.world.impact(pos, 80.0 * impact_speed)` (crushing `Glass`/`Ice` roofs below!) and, if Fuel variant, triggers `city.world.explode(pos, 4.0, 4, 800.0)`.
- `balance_beam_hazard.gd` (`class_name BalanceBeamHazard extends WorldHazard`):
  - Static fulcrum pedestal (`StaticBody3D`) + real **`VoxelFragment` plank** (`6.5 × 0.35 × 1.8 m` built via `city.world.build_box` + `city.bodies.tear_box` or `VoxelFragment` created in `Bodies` from a box `SdfGrid` of `Mat.TIMBER` / `Mat.STEEL`!) pinned at its center via a `HingeJoint3D` (`angular_limit` `±32°`, gentle angular damping so it sits still until weighted).
  - Because the plank is a real `VoxelFragment` managed by `Bodies`, `SiphonSprayer._impact()` natively fuses sprayed solid voxels onto it (shifting mass & center-of-mass!) and universal voxel chemistry (fire, charge, Magnet) works automatically. Cleanly frees the `HingeJoint3D` & plank body on tile eviction.

- [ ] **Step 5: Commit**

```bash
git add game/world/toys/wind_fan_toy.gd game/world/toys/heavy_steel_cap_toy.gd game/world/toys/pressure_tank_toy.gd game/world/hazards/brittle_slab_hazard.gd game/world/hazards/electrified_grate_hazard.gd game/world/hazards/suspended_load_hazard.gd game/world/hazards/balance_beam_hazard.gd
git commit -m "feat(hazards,toys): add WindFan, HeavySteelCap, PressureTank, and 4 physics obstacles"
```

---

### Task 8: Rolling Tile-Window Streaming & Whole-World Scatter (`WorldHazards`, `Pickups`, `ToyProps`, `CityWorld`)

**Files:**
- Create: `game/world/world_hazards.gd`
- Modify: `game/world/pickups.gd`
- Modify: `game/world/toy_props.gd`
- Modify: `game/world/city_world.gd`
- Modify: `game/world/city_world.tscn`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_tile_sites(gx, gz)`, `get_poi_sites()`, `get_tile_pitch()` (Task 4); `VoxelWorld.register_collapsible()` / `unregister_collapsible()` (Task 1); all 13 hazards/toys (Tasks 6–7).
- Produces:
  - `class_name WorldHazards extends Node`: manages both POI hazards/collapsibles and rolling `~120 m` (`±4` tiles, `165 m` eviction hysteresis) tile-streamed hazards & collapsibles; tracks persistent `_cleared_ids: Dictionary[StringName, bool]`.
  - `Pickups`: adds rolling tile-window streaming for `SKYLINE` & Open-Ocean chests, persistent `_opened_ids: Dictionary[StringName, bool]`, and updates `unopened_within(from, max_range)` so `ChestLocator` pings POI + `SKYLINE` + Ocean chests seamlessly.
  - `ToyProps`: adds rolling tile-window streaming for `SKYLINE` & Open-Ocean toys (including `wind_fan`, `pressure_tank`, `heavy_steel_cap`, and the 5 existing scattered toys), persistent `_depleted_ids: Dictionary[StringName, bool]`, and `REACTIVE_SAFE_DIST = 6.0 m` anti-self-detonation check across toys & hazards.

- [ ] **Step 1: Create `game/world/world_hazards.gd`**

Implement `WorldHazards` (`@export var city: CityWorld`):
- `const TILE_RADIUS := 4` (`4 × 30 m = 120 m`), `const EVICT_DIST := 165.0`, `const NEAR := Loot.NEAR` (`40.0`), `const REACTIVE_SAFE_DIST := 6.0`.
- `lay()`: resets proxies/live nodes/`_loaded_tiles`/`_cleared_ids`, calls `city.world.clear_collapsibles()`, loads `poi_sites := city.generator.get_poi_sites()`:
  - Registers every POI collapsible via `city.world.register_collapsible(c.id, c.support_aabb, c.upper_aabb, c.threshold)`.
  - Instantiates distant proxies for each POI hazard slot (rolling deterministic kind per `(seed, site_id, slot)`—e.g. `pit_cap` → `HeavySteelCapToy`, `den_interior` → `[WindFanToy, LavaPoolHazard, ArcPylonHazard, ThornVinesHazard, PressureTankToy]`, `wall` → `[ThornVinesHazard, CryoVentHazard, SteamLeakHazard, ElectrifiedGrateHazard]`, `bridge_gap` → `[BrittleSlabHazard, BalanceBeamHazard]`, `overhang` → `[SuspendedLoadHazard]`, `floor`/`ocean_deck` → full harsh pool—skipping any reactive hazard within `REACTIVE_SAFE_DIST` of an already-placed igniter/explosive).
- `_process(dt)` at `2 Hz`:
  - Computes active `(gx, gz)` tiles within `TILE_RADIUS` of each player using `pitch := city.generator.get_tile_pitch()`.
  - On new tile entry: calls `city.generator.get_tile_sites(gx, gz)`, spawns proxies for non-cleared hazards, registers non-triggered collapsibles with `city.world.register_collapsible(...)`.
  - Promotes proxies within `NEAR` (`40 m`) once `city.world.is_area_ready(..., true)` to live instances, connecting `cleared` (or `ToyProp` depletion) to `_cleared_ids[site_id] = true`.
  - Evicts tiles whose center is `> EVICT_DIST` (`165 m`) from every player: frees tile proxies/live nodes and calls `city.world.unregister_collapsible(c.id)`.
- Connect `city.world.terrain_detached` so whenever a collapsible snaps, `WorldHazards` records `_collapsed_ids[collapsible_id] = true`, ensuring re-entering an evicted tile never re-registers an already-collapsed structure!

- [ ] **Step 2: Add rolling tile-window streaming & persistence to `game/world/pickups.gd`**

- Keep existing static POI `plan` (including Starter Pier `Bloody Burn` + Anchor Island guaranteed `Intake`!).
- Add `_opened_ids: Dictionary` (StringName -> true), `_tile_entries: Dictionary` (Vector2i -> Array of chest entries), `_tile_proxies`, `_tile_live`.
- At `2 Hz`, enter/evict tiles in the same `TILE_RADIUS = 4` / `EVICT_DIST = 165.0` window using `city.generator.get_tile_sites(gx, gz)["chests"]`, deterministically rolling relic IDs by `hash([seed, site_id])` and skipping any `site_id` in `_opened_ids`.
- Update `mark_opened(idx)` / add `mark_opened_id(site_id)` (stored on `Pickup.site_id`), and include active non-opened `_tile_entries` inside `unopened_within(from, max_range)` so `ChestLocator` tracks `SKYLINE` and Open-Ocean chests identically to POI chests!

- [ ] **Step 3: Add rolling tile-window streaming & new toy kinds to `game/world/toy_props.gd`**

- Register `wind_fan` (`WindFanToy`) and `pressure_tank` (`PressureTankToy`) in `ToyProps` pools (weighted moderately across mid/high POIs and `SKYLINE`/Ocean tiles).
- Add `TILE_RADIUS = 4` / `EVICT_DIST = 165.0` tile streaming consuming `city.generator.get_tile_sites(gx, gz)["toys"]` (both `open` and `encased` slots), respecting `_depleted_ids` and `REACTIVE_SAFE_DIST = 6.0 m` against tile hazards (`get_tile_sites["hazards"]`).
- Preserve Anchor Island's `ANCHOR_TRIO` (`brazier`, `rubber_pad`, `fuel_drum`).

- [ ] **Step 4: Wire `WorldHazards` into `game/world/city_world.tscn` and `game/world/city_world.gd`**

- Add `WorldHazards` node (`script = res://game/world/world_hazards.gd`, `city = NodePath("..")`) to `city_world.tscn`.
- Add `@onready var world_hazards: WorldHazards = $WorldHazards` in `city_world.gd` and call `world_hazards.lay()` alongside `landmarks.lay()`, `pickups.lay()`, and `toy_props.lay()` in `_ready()`.

- [ ] **Step 5: Commit**

```bash
git add game/world/world_hazards.gd game/world/pickups.gd game/world/toy_props.gd game/world/city_world.gd game/world/city_world.tscn
git commit -m "feat(world): stream worldwide SKYLINE and open-ocean hazards, chests, and toys"
```

---

### Task 9: Focused Verification Suite (Run Once After Full Implementation — `AGENTS.md`)

**Files:**
- Create: `tests/verify_worldwide_challenges.gd`
- Create: `tests/verify_peak_climb_and_collapse.gd`
- Create: `tests/verify_hazards_and_chemistry.gd`

**Interfaces:**
- Consumes: Complete implementation from Tasks 1–8.
- Produces: Three focused headless Godot verification scripts pinning every spec invariant and all 5 Review Focus failure modes.

- [ ] **Step 1: Write `tests/verify_worldwide_challenges.gd`**

Headless `SceneTree` script checking across 5 seeds `[1, 7, 42, 108, 999]`:
1. All 24 primitive families appear across sampled POIs, `SKYLINE` tiles, and Open-Ocean tiles; `get_tile_sites(gx, gz)` is deterministic across repeated calls.
2. Geometry invariants: zero `Mat.FOUNDATION` voxels inside stamped obstacle bounds; sealed vaults (`GRAND_SEAM_VAULT`, `OPEN_HAZARD_DEN` roof, `DOUBLE_DECK_DROP`, `OCEAN_SEA_CAGE`) have zero walk-in openings `> 0.50 m` (capsule clearance probe fails through every peek-slot/eye-socket) and use `Mat.STEEL`/`Mat.RUSTED_STEEL` outer shells.
3. Starter Pier (`Bloody Burn`) and closest Anchor Island (`Intake` + `ANCHOR_TRIO`) preserved.
4. **Review Focus #1 (Tile eviction & re-entry persistence):** Load a `SKYLINE` tile, open its chest and clear a hazard, move player `> 170 m` away until tile evicts, return, and assert neither chest nor cleared hazard respawns and `VoxelWorld` collapsible count does not grow.
5. `ChestLocator` query (`pickups.unopened_within`) returns nearby `SKYLINE` and Open-Ocean chests.
6. **Review Focus #4 (Zero spawn-time self-detonation):** Run a `240`-frame (`4 s`) live soak with zero player input on a populated city area and assert zero unexpected explosions or fires.

- [ ] **Step 2: Write `tests/verify_peak_climb_and_collapse.gd`**

Headless `SceneTree` script inside `flat_room = true` checking:
1. ***PEAK* climbing:** Dry vertical wall climb max height is within `7.5 .. 10.5 m`; idle hanging drains `grip` (`> 0`); `OVERHANG_MIN_Y == -0.70`; overhang drain rate is `> 2.2×` vertical drain; reducing `player.health` to `30.0` does **not** reduce max `climb.grip` (`== 1.0`).
2. **Review Focus #2 (Solid-wall `E` occlusion vs. peek-slot Magnet heist):** Build a `1.0 m` solid `Mat.STEEL` wall with a chest behind it at `1.6 m` → `player.nearest_interactable()` returns `null`; cut a `0.40 m` peek-slot and Magnet-pull the chest toward it → chest halts cleanly inside the slot (does not clip through) and `player.nearest_interactable()` returns the chest!
3. **Review Focus #3 (1-voxel splinter survival on C++ `< 0.10` cross-section collapse):** Build a `STILT_PLATFORM` + `FELLING_MAST` + register collapsibles + build a large `16 × 16 × 16 m` floating block (unregistered); dig `~92%` of the stilt/mast cross-section leaving a stray corner voxel → assert `terrain_detached` fires, splinter stub is erased, `Bodies` spawns a falling `VoxelFragment` (and `FELLING_MAST` receives non-zero angular topple velocity), while the floating block remains 100% intact.

- [ ] **Step 3: Write `tests/verify_hazards_and_chemistry.gd`**

Headless `SceneTree` script inside `flat_room = true` checking:
1. `ThornVinesHazard`: contact hurts player & detaches climb; Fire shot clears it; Frost shot makes it brittle and follow-up shot shatters it.
2. `LavaPoolHazard`: contact deals burn Injury + raises `exposure.heat`; Water/Frost shot builds `Mat.ROCK` + erupts `Geyser` + clears pool.
3. `ArcPylonHazard`: shocks & knocks back uninsulated player; player standing on `Mat.RUBBER` takes `0` shock.
4. `CryoVentHazard`: chills player; spraying solid voxels in front of nozzle sets `plugged == true` and stops harm.
5. `WindFanToy`: `WindCone` pushes player & strips climber; firing Fire/Frost into it sets `wind_cone.carry`.
6. **Review Focus #5 (Non-carryable heavy cap & safe carried-toy bite):** `HeavySteelCapToy` has `carryable == false` (`player.nearest_carryable_toy()` returns `null`) and `magnetic == true` (`Magnet` pulls it when Steel is charged); standing on an unheld lit `BlazingBrazier` hurts the player, while holding it via `begin_hold()` deals `0` self-damage; `PressureTankToy` stays inert under Frost and explodes under Fire; `BalanceBeamHazard` tilts when solid voxels are sprayed onto one end (`VoxelFragment`).

- [ ] **Step 4: Build & run the 3 focused verification scripts**

Run:
```bash
./tools/build.sh && godot --headless --path . --script res://tests/verify_worldwide_challenges.gd && godot --headless --path . --script res://tests/verify_peak_climb_and_collapse.gd && godot --headless --path . --script res://tests/verify_hazards_and_chemistry.gd
```
Expected: All 3 scripts exit `0` with `ALL CHECKS PASSED`. Fix any failures before committing.

- [ ] **Step 5: Commit**

```bash
git add tests/verify_worldwide_challenges.gd tests/verify_peak_climb_and_collapse.gd tests/verify_hazards_and_chemistry.gd
git commit -m "test: add focused verification for worldwide challenges, PEAK climb, collapse, and hazards"
```
