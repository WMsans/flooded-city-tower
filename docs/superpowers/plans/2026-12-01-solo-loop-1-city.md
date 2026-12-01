# Solo Loop 1: City Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A seeded, flooded, cel-shaded city you can walk around, proven to run at 60 fps before gameplay is built on it.

**Architecture:** Both engines are copied into this project. A C++ `CityTerrainGenerator` is added to the local dk_voxel copy; GDScript assembles the world, flood and look. The last task is a performance gate: plans 2 and 3 start only when it passes.

**Tech Stack:** Godot 4.7.2, Jolt, C++17 GDExtension (godot-cpp 507ed9d), SCons, GDScript.

**Spec:** `docs/superpowers/specs/2026-12-01-solo-loop-design.md` (part 1 of 3; see `-2-loop.md`, `-3-behaviours.md`)

## Global Constraints

These hold for all three plans.

- Godot 4.7, Jolt, GDScript for the game; C++ only for the city generator and the frost and thermal-shock rules.
- Never edit `../dk-voxel-engine` or `../AllKindsOfRendering/tk-building-engine`. `addons/tk_build` stays a clean copy.
- Cell size 0.5 m; at most 32 materials; `BondServer.max_parts` 1,000; chemistry 10 Hz.
- Waterline starts at y = 0. Flood rises 6 m in the night.
- No code that assumes one player: take a player argument or iterate group `player`. No networking scaffolding.
- Player-facing names and looks are original (salvaged city machinery). No names, art or layouts from another game.
- No combo list: no code, data or hint for a specific pair.
- Player on collision layer 2, parts and terrain on layer 1, mutants on layer 3. Builds do not mask layer 2.
- Target p99 ≤ 16.7 ms at 1920×1080 on the creator's M1 (8 GB), dynamic resolution on.
- Godot colour/format: tabs in GDScript, typed code, short doc comments, as in both addons.
- Work on branch `solo-loop`.

## Review Focus

1. A seed of 0, or a negative or huge seed, still gives a full city (tests in Task 2).
2. Chunk borders: towers that straddle blocks, negative coordinates included, have no seams or differing voxels (Task 2).
3. A player spawning before collision is ready must not fall through the foundation (Task 4).
4. A fresh clone with no built libraries and no `.godot` must set up with one command (Task 1).
5. A window smaller or larger than 1080p keeps the flood's horizon and water shader intact (Task 4, manual check).

---

### Task 1: Local engine copies and test harness

**Files:**
- Create: `addons/dk_voxel/**`, `addons/tk_build/**`, `native/**`, `ENGINE_VERSIONS.md`, `tools/setup.sh`, `tests/run.sh`, `tests/lib.gd`, `tests/test_engines.gd`
- Modify: `.gitignore`, `project.godot`

**Interfaces:**
- Produces: `tools/setup.sh` (builds both libraries, writes `.godot/extension_list.cfg`, imports); `tests/run.sh [name...]` (runs `tests/test_<name>.gd` headless, all when none given, exits non-zero on any failure); `tests/lib.gd`:
  `class_name TestLib extends SceneTree` with `check(ok: bool, what: String) -> void`, `step(n: int) -> void` (physics frames), `wait(s: float) -> void`, `until(s: float, c: Callable) -> bool`, `box(pos: Vector3, mass := 1.0, size := Vector3.ONE) -> RigidBody3D`, `small_world() -> Dictionary` (`{world: VoxelWorld, bonds: BondServer, bridge: VoxelBridge}`: bounded 8×4×8 chunks, empty, material set loaded, a viewer with `chemistry_distance` 40), `done() -> void` (quits with the failure count). Subclasses override `_run() -> void`.

- [ ] **Step 1:** Export the sources without git history: `git -C ../dk-voxel-engine archive 45e7d83 addons/dk_voxel` and `git -C ../AllKindsOfRendering/tk-building-engine archive e9c88a5 addons/tk_build native`, unpacked at the project root. Git-ignore `addons/*/bin/`, `addons/dk_voxel/{build,thirdparty}/`, `native/{build,thirdparty}/`, `.sconsign.dblite`. `ENGINE_VERSIONS.md` lists both commits and a "Local changes" section.
- [ ] **Step 2:** Write `tools/setup.sh`: run `addons/dk_voxel/build.sh --release --test` and `native/build.sh --release`, then write the extension list **before** any editor run (an editor that finds a new extension and quits at once crashes; see `tests/voxel/run.sh` in tk_build), then `godot --headless --path . --editor --quit`.
- [ ] **Step 3:** Set in `project.godot`: 3D physics layer names (1 `solid`, 2 `player`, 3 `mutant`), input actions `move_forward/back/left/right`, `jump`, `sprint`, `dive`, `hand_grab`, `hand_throw`, `hand_push`, `hand_pull`, `hand_yaw_left/right`, `hand_pitch_up/down`, `hand_bond`, `hand_unbond`, `use_tool`, `slot_next`, `slot_prev`, `pocket`, `drop`, `interact`, `restart`.
- [ ] **Step 4:** Write the failing `tests/test_engines.gd`:

```gdscript
extends TestLib
func _run() -> void:
	var w := small_world()
	w.world.build_box(Transform3D(Basis(), Vector3(8, 4, 8)), Vector3(2, 1, 2), 2, true)
	await wait(1.0)
	var part: RigidBody3D = w.bridge.tear_box(Transform3D(Basis(), Vector3(8, 4, 8)), Vector3(1, 1, 1), 250)
	check(part != null, "a torn voxel box becomes a part")
	check(part.mass > 3000.0 and part.mass < 6000.0, "weighing real timber (%.0f kg)" % part.mass)
	w.bonds.set_anchored(part, true)
	check(w.bonds.is_anchored(part), "and can be anchored")
```

- [ ] **Step 5:** Run `tests/run.sh engines` → FAIL (no harness). Write `tests/lib.gd` and `tests/run.sh`. Run again → `0 failed`, exit 0.
- [ ] **Step 6:** Verify a fresh clone: `git clone . /tmp/fct-check && /tmp/fct-check/tools/setup.sh && /tmp/fct-check/tests/run.sh` → `0 failed`; remove the clone.
- [ ] **Step 7:** Commit `feat: local engine copies and test harness`.

### Task 2: City generator

**Files:**
- Create: `addons/dk_voxel/src/terrain/city_terrain.h`, `city_terrain.cpp`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.{h,cpp}`, `addons/dk_voxel/SConscript`, `addons/dk_voxel/SConstruct` (selftest source), `addons/dk_voxel/src/selftest.cpp`, `ENGINE_VERSIONS.md`
- Test: `addons/dk_voxel/src/selftest.cpp`, `tests/test_city.gd`

**Interfaces:**
- Produces (C++): `enum CityMaterial : uint8_t { RUBBLE=0, CONCRETE=1, TIMBER=2, STEEL=3, GLASS=4, ICE=5, FUEL=6, WATER=7, BROKEN_CONCRETE=8, RUBBER=9, FOAM=10, CHAR=11, FOUNDATION=12, SLUDGE=13, PERMAFROST=14 }`; `struct CityTerrain : Generator { uint32_t seed; }`.
- Produces (Godot): `CityTerrainGenerator` with `seed: int` (any int, taken modulo 2³²), `is_solid(pos: Vector3) -> bool`, `get_spawn_points(kind: StringName) -> PackedVector3Array` for kinds `crate`, `drum`, `tank`, `slab`, `backpack`, `player`, `core`, and `get_towers() -> Array[Dictionary]` (`{aabb: AABB, cluster: int, kind: StringName}`; `kind` is `tower`, `landmark` or `skyline`; clusters 0–2, −1 otherwise).

Layout (spec values): foundation 16×16 m centred on the origin, top at y = 2, solid `FOUNDATION` down to the bed. Bed is solid `RUBBLE` below y = −14. Three clusters at 60–90 m, 120° apart with ±20° jitter, each 4–6 towers, footprints 12–20 m, roofs 15–50 m, gaps 6–14 m, no overlaps. One landmark, 110 m tall, at 150 m. Skyline: a hashed 40 m grid beyond 200 m, 35% filled, 20–80 m tall.
Tower interior: 1 m concrete floors every 4 m, 1 m steel corner and mid columns, 1 m glass facade with openings, timber partitions, one 4×4 m stair shaft with steps no higher than 0.5 m, at least one opening 2 m wide between y = −1 and 3. 10–25% of the shell is broken away by noise, never the columns or the shaft.

- [ ] **Step 1:** Add selftest checks and see them fail to compile: for seeds 0, 1, 0xFFFFFFFF — generating block (−8,−8,−8) twice, and from two threads in opposite order, gives identical bytes; every material id is ≤ 14; the cluster towers do not overlap; the voxel shared between neighbouring blocks is computed identically from either side's origin; the foundation top at (0, 1.9, 0) is solid and (0, 2.1, 0) is air.
- [ ] **Step 2:** Implement `CityTerrain::generate_block`, using `core/noise.h`'s `hash3` and a per-thread `ColumnCache` of the towers overlapping a column block; air fast-path above the tallest overlapping tower. Solids use `sdf_to_density` of box distances so walls are flat. Run `addons/dk_voxel/build.sh --test` → no `FAIL`.
- [ ] **Step 3:** Write the failing `tests/test_city.gd` for seeds −1, 0, 7, 2³¹:

```gdscript
# for each seed: g = CityTerrainGenerator.new(); g.seed = s
check(g.get_towers().filter(func(t): return t.cluster >= 0).size() in range(12, 19), "12-18 cluster towers")
for kind in [&"crate", &"drum", &"tank", &"slab"]:
	check(g.get_spawn_points(kind).size() >= 6, "%s points" % kind)
check(g.get_spawn_points(&"crate").size() >= 28, "crates for every device twice")
check(g.get_spawn_points(&"backpack").size() == 1 and g.get_spawn_points(&"core").size() == 1, "one each")
# every spawn point: is_solid(p) is false, and is_solid(p - Vector3(0, 1.2, 0)) is true
# sightlines: eye = foundation top + 1.7; each cluster has a tower whose roof corner is unobstructed, marching is_solid every 1 m
# from each cluster's tallest roof: the landmark, the foundation and one other cluster are visible
```

- [ ] **Step 4:** Implement `CityTerrainGenerator` and register it in `dk_voxel_register_terrain`. If a seed's sightline fails, the generator retries the layout with `seed + attempt` hashed (up to 16 attempts) — sightline checks run inside `create_generator` on tower boxes only, so `is_solid`-level checks in the test may not disagree. Rebuild; run `tests/run.sh city` → `0 failed`.
- [ ] **Step 5:** Commit `feat: city generator`.

### Task 3: Materials

**Files:**
- Create: `game/materials/city_materials.tres`, `game/materials/material_ids.gd`, `tests/test_materials.gd`

**Interfaces:**
- Produces: `class_name Mat` with int constants matching `CityMaterial`, and `static func set_() -> VoxelMaterialSet`.

- [ ] **Step 1:** Failing test: the set has 15 defs; every `Mat` constant's def `name` matches; a 1 m³ torn piece of timber, foam, rubber, glass floats-class (`get_mass()` < 1000) and concrete, steel, rubble does not; `FOUNDATION` survives `dig_sphere` at power 254; burning timber (fire element, 600°, strength 1) leaves `CHAR` within 20 s.
- [ ] **Step 2:** Start from the engine's demo `city_materials.tres` (copy it from commit 45e7d83). Add: rubber (density 950, bounce 0.8, friction 1.2, ignition 300, burn 25 s, fire_spread 0.6, resistivity −1), foam (density 60, hardness 0, ignition 150, burn 1.5 s, spread 1), char (density 350, hardness 0, resistivity 8, ignition 350, burn 20 s, burn temperature 900), foundation (hardness 255, density 2400), sludge (hardness 0, friction 0.2, density 1900), permafrost (hardness 3, density 1900, melts above 5 to rubble, rest −5). Timber: `burnt_material` = char, `burn_duration` 12.
- [ ] **Step 3:** `tests/run.sh materials` → `0 failed`. Commit `feat: city material set`.

### Task 4: World scene, flood and look

**Files:**
- Create: `game/world/city_world.tscn`, `game/world/city_world.gd`, `game/world/flood.gd`, `game/look/**` (copied from the engine demo: `cel/`, `water_material.tres`, `dynamic_resolution.gd`, `voxel_flames.gd`, `voxel_util.gd`), `game/player/player.gd`, `game/player/player.tscn`, `game/main.tscn`, `game/main.gd`, `tests/test_world.gd`
- Modify: `project.godot` (main scene)

**Interfaces:**
- Produces: `class_name CityWorld extends Node3D`: `world: VoxelWorld` (with meta `tk_anchor`), `bonds: BondServer`, `bridge: VoxelBridge`, `flood: Flood`, `generator: CityTerrainGenerator`, `@export var run_seed: int`, `signal ready_to_play`, `func foundation_aabb() -> AABB`.
- Produces: `class_name Flood extends Node3D`: `level: float` (setter moves the plane and sets `world.flood_height`), `func rise_to(y: float, seconds: float) -> void`, `func depth_at(p: Vector3) -> float` (positive under water).
- Produces: `class_name Player extends CharacterBody3D` in group `player` and `tk_rider`, on layer 2, masking layers 1 and 3, 1.8 m tall, camera at 1.65 m, `active: bool`; walk 5 m/s, sprint 8 m/s, jump 9 m/s, gravity 24. (Plan 2 extends it.)

World values: endless (`bounds_size` zero), `far_levels` 3, viewer `view_distance` 128, `vertical_view_distance` 96, `collision_distance` 40, `chemistry_distance` 30. Flood plane 4 km, follows the camera in x/z, uses `voxel_water.gdshader` with its own material; compositor order as in the demo: cel, scene colour, underwater. Below the plane, underwater fog and tint switch on from `Flood.depth_at(camera)`, not from `is_in_liquid`.

- [ ] **Step 1:** Failing `tests/test_world.gd`: `ready_to_play` fires within 60 s headless; the player starts inactive, and after activation stands on the foundation (y within 0.2 of 2.0) 2 s later; `flood.level = 3` sets `world.flood_height` to 3 and `depth_at(Vector3(0, 1, 0))` to 2; a burning timber part at y = 1 is out 3 s after the level reaches 3.
- [ ] **Step 2:** Implement. The player activates only when `is_area_ready(foundation_aabb().grow(8), true)`.
- [ ] **Step 3:** `tests/run.sh world` → `0 failed`. Run the game windowed, look at it from the foundation, under water, and at 1280×720 and 2560×1440: horizon reaches the fog, no seams in the flood, clusters and landmark visible. Save screenshots to the scratchpad.
- [ ] **Step 4:** Commit `feat: playable flooded city`.

### Task 5: Performance gate

**Files:**
- Create: `benchmarks/bench_city.gd`, `benchmarks/README.md`

**Interfaces:**
- Consumes: `CityWorld`, `Flood`.
- Produces: `benchmarks/results/*.json` and the gate's verdict in `benchmarks/README.md`.

- [ ] **Step 1:** Write the benchmark (VSync off, 1920×1080, dynamic resolution on, `template_release` libraries): views from the foundation toward each cluster and the landmark, a rooftop pan, a 30 s walk through a tower, a 30 s flight; each with and without the load: a 300-part timber/steel tower with 30 parts burning, and 60 stand-in crawlers (`RigidBody3D` capsules, 6 rays each per tick). Record p50/p99 frame time, render scale, chemistry tick p95, and load time.
- [ ] **Step 2:** Run three times. Target: p99 ≤ 16.7 ms with the load in every view, render scale ≥ 0.7.
- [ ] **Step 3:** If missed, cut in this order, re-measuring after each, and keep the least that passes: `far_levels` 3→2, skyline fill 35%→20%, facade noise detail, shadow distance, view distance 128→96, crawlers 60→40 (then tell the creator: the swarm numbers change).
- [ ] **Step 4:** Record the numbers and the cuts in `benchmarks/README.md`. Commit `perf: city benchmark and gate`. **Stop and report to the creator before plan 2.**
