# Flooded Archipelago & 5-POI City Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the hollow, cramped city building generator with a Wind Waker-style flooded archipelago of solid unenterable ruined buildings (BotW hills), five risk/reward POI archetypes (Islands, Huge Voxel Ships, Huge Walls, Floating Islands, Beacon Spire), and PEAK-style random exterior primitive scatter.

**Architecture:** `CityTerrain` in `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}` places macro `CityPOI` entries in radial archipelago bands with open-water clearances and BotW sightline validation, then runs a deterministic PEAK scatter pass that attaches oriented `CityProp` primitives (OBBs, cylinders, noisy rock blobs; additive or subtractive) to each POI without climb-path verification. Per-block voxel evaluation uses thread-local XZ column caching and 3D AABB culling, skipping fine props on far LODs while preserving macro silhouettes.

**Tech Stack:** C++17 GDExtension (`addons/dk_voxel`, built via `./addons/dk_voxel/build.sh`), Godot 4.7 GDScript, headless tests via `./tests/run.sh`.

**Spec:** `docs/superpowers/specs/2026-12-02-archipelago-poi-city-design.md`

## Global Constraints

- C++ changes stay strictly in project-local `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}` and `terrain_resources.{h,cpp}` — never edit upstream engine repos.
- `CityTerrain::generate_block(origin, cell, out)` must remain deterministic and thread-safe (pure function of `seed`, `origin`, `cell`).
- Voxel cell size is `0.5 m` near field; all structural features and scattered props are chunky (≥ `1.0 m` in at least two axes).
- Total voxel materials must stay ≤ 32 (this plan expands 14 → 19 using existing `1024×1024` PBR textures in `game/materials/textures/`).
- Starter foundation remains `16×16 m` (`[-8, +8]`) at `y = +2.0 m`; seabed at `y = -14.0 m`; Day 1 waterline at `y = 0.0 m`.
- No enterable building interiors, no climb-path verification, and no IP-copied player-facing names.
- Performance target: ≤ `16.7 ms` p99 at 1080p with dynamic resolution on M1 (8 GB).

## Review Focus

- **Extreme/negative seeds (`-1`, `0`, `2147483648`):** Must stay deterministic with zero NaN transforms or layout failures (pinned in Task 2).
- **Material index desync:** `CityMaterial` (C++), `Mat` (GDScript), and `city_materials.tres` must stay in exact 1:1 order with all four `1024×1024` PBR maps (pinned in Task 1).
- **Floating Islands clipping sea-level POIs or blocking Spire sightlines:** Must maintain ≥ `20 m` 3D clearance from all other POIs and keep foundation-to-Spire sightline clear (pinned in Task 2).
- **Far-LOD disappearance:** Evaluating POIs at coarse LODs (`cell = 2.0`, `4.0`) must keep macro silhouettes (Spire, Huge Walls, Ships, Floating Islands) solid and never crash when skipping fine props (pinned in Task 3).
- **PEAK props invading the starter foundation:** Scattered props must never enter the foundation's clear water zone (`[-18, +18]` XZ) or block `player`/`core` spawns (pinned in Task 4).

---

### Task 1: Extend Material Palette with Existing PBR Textures

**Files:**
- Modify: `game/materials/city_materials.tres`
- Modify: `game/materials/material_ids.gd`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h:11-28`
- Test: `tests/test_materials.gd`

**Interfaces:**
- Produces:
  - `CityMaterial` enum values in `addons/dk_voxel/src/terrain/city_terrain.h`: `CITY_BRICK = 14`, `CITY_OVERGROWTH = 15`, `CITY_ROCK = 16`, `CITY_SAND = 17`, `CITY_RUSTED_STEEL = 18`, `CITY_MATERIALS = 19`.
  - `Mat` constants in `game/materials/material_ids.gd`: `BRICK := 14`, `OVERGROWTH := 15`, `ROCK := 16`, `SAND := 17`, `RUSTED_STEEL := 18`.
  - Matching `VoxelMaterialDef` entries `14..18` in `game/materials/city_materials.tres`.

- [ ] **Step 1: Write the failing material test assertions in `tests/test_materials.gd`**

Update `tests/test_materials.gd` to assert:
- `defs.size() == 19` and `ids.size() == 19`.
- `textured` includes `"BRICK"`, `"OVERGROWTH"`, `"ROCK"`, `"SAND"`, `"RUSTED_STEEL"` (all four PBR maps present, `albedo.get_size() == Vector2(1024, 1024)`).
- `FLOATS` includes `"BRICK": false`, `"ROCK": false`, `"SAND": false`, `"RUSTED_STEEL": false`, `"OVERGROWTH": true`.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh materials`
Expected: FAIL (`19 materials (14)`).

- [ ] **Step 3: Add the 5 materials to `city_materials.tres`, `material_ids.gd`, and `city_terrain.h`**

- In `game/materials/city_materials.tres`, add `ext_resource` entries for existing `1024×1024` PBR maps:
  - `red_bricks_01` → `VoxelMaterialDef` `"Brick"` (hardness 3, density 2000, friction 0.85, fireproof)
  - `grass_01` → `VoxelMaterialDef` `"Overgrowth"` (hardness 1, density 900, friction 0.8, flammable: ignition 260, burn_duration 8, burnt_material `10` Char)
  - `cliff_stone_01` → `VoxelMaterialDef` `"Rock"` (hardness 4, density 2600, friction 0.9, fireproof)
  - `sand_01` → `VoxelMaterialDef` `"Sand"` (hardness 1, density 1600, friction 0.75, fireproof)
  - existing `steel` textures tinted warm rust (`color_a = Color(0.55, 0.25, 0.14, 1)`, `color_b = Color(0.72, 0.36, 0.2, 1)`) → `VoxelMaterialDef` `"Rusted steel"` (metallic 0.7, roughness 0.65, hardness 4, density 7600, friction 0.65, `chem_electrical_resistivity = 0.2`)
  Append all 5 sub-resources in order to `materials = Array[VoxelMaterialDef]([...])`.
- In `game/materials/material_ids.gd`, add `BRICK := 14`, `OVERGROWTH := 15`, `ROCK := 16`, `SAND := 17`, `RUSTED_STEEL := 18`.
- In `addons/dk_voxel/src/terrain/city_terrain.h`, add `CITY_BRICK`, `CITY_OVERGROWTH`, `CITY_ROCK`, `CITY_SAND`, `CITY_RUSTED_STEEL` before `CITY_MATERIALS`.

- [ ] **Step 4: Rebuild `dk_voxel` and run material tests**

Run: `./addons/dk_voxel/build.sh && ./tests/run.sh materials`
Expected: `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/materials/city_materials.tres game/materials/material_ids.gd addons/dk_voxel/src/terrain/city_terrain.h tests/test_materials.gd
git commit -m "feat(materials): add brick, overgrowth, rock, sand, and rusted steel"
```

---

### Task 2: Archipelago Layout, `CityPOI` / `CityProp` Data Model & `get_pois()` API

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.h`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.cpp`
- Test: `tests/test_city.gd`

**Interfaces:**
- Consumes: `CityMaterial` enum from Task 1.
- Produces:
  - `struct CityProp` and `struct CityPOI` in `addons/dk_voxel/src/terrain/city_terrain.h` (`CityPOI::Kind`: `ISLAND`, `SHIP`, `WALL`, `FLOATING_ISLAND`, `SPIRE`, `RUIN_CLUSTER`, `SKYLINE`; `CityTerrain::pois` vector).
  - `CityTerrainGenerator::get_pois() -> Array` returning `Dictionary` items with keys `"aabb": AABB`, `"kind": StringName` (`&"island"`, `&"ship"`, `&"wall"`, `&"floating_island"`, `&"spire"`, `&"ruin_cluster"`), `"tier": int` (`1..5`), `"center": Vector3`.
  - `CityTerrainGenerator::get_towers() -> Array` kept as a compatibility wrapper returning non-skyline POIs (mapping `SPIRE` → `&"landmark"`).

- [ ] **Step 1: Write the failing archipelago layout & sightline tests in `tests/test_city.gd`**

Replace the old cluster-tower count check in `tests/test_city.gd` with assertions across `SEEDS = [-1, 0, 7, 2147483648, 12345, 99, 4, 31337]`:
- `g.get_pois()` returns `island` (3..4), `ship` (2..3), `wall` (2), `floating_island` (3..4), `spire` (1), `ruin_cluster` (2..3).
- Every POI AABB has finite non-zero size and stays outside the starter foundation clear zone (`[-18, +18]` XZ).
- Minimum horizontal gap between any two distinct sea-level POIs is `>= 28.0 m` (2D AABB edge-to-edge distance).
- Minimum 3D gap between any `floating_island` and every other POI is `>= 20.0 m`.
- Sightlines: from foundation eye `(0, 3.7, 0)`, at least 2 `island`s, 1 `ship`, 1 `wall`, 1 `floating_island`, and the `spire` are visible; from the top of every `island` and `ship`, both the foundation and `spire` are visible.
- Determinism: `seed 5 == seed 5` and `seed 5 != seed 6` on `get_pois()`.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh city`
Expected: FAIL (`get_pois` not found).

- [ ] **Step 3: Implement `CityPOI`, `CityProp`, archipelago `lay_out()`, `sightlines()`, macro box stubs, and `get_pois()`**

- In `city_terrain.h`, define `CityProp` (`Shape { OBB, CYLINDER, ROCK_BLOB }`, `pos`, `half_extents`, `rot_axis`, `rot_angle`, `material`, `noise_amp`, `carve`, `far_visible`, `bmin`, `bmax`) and `CityPOI` (`Kind`, `center`, `yaw`, `bmin`, `bmax`, `tier`, `id`, `std::vector<CityProp> props`). Replace `towers` with `std::vector<CityPOI> pois`.
- In `city_terrain.cpp`:
  - Implement `lay_out(uint32_t attempt)` placing:
    - 3–4 `ISLAND`s at radius `45–85 m`, `tier = 1`, `y = -14..22 m`.
    - 2–3 `SHIP`s at radius `75–130 m`, `tier = 2`, `y = -4..24 m`.
    - 2–3 `RUIN_CLUSTER`s at radius `75–130 m`, `tier = 1`, `y = -14..42 m`.
    - 2 `WALL`s at radius `130–185 m`, `tier = 3`, `y = -14..65 m`, angled tangentially around the basin.
    - 1 `SPIRE` at radius `140–185 m`, `tier = 5`, `y = -14..120 m`.
    - 3–4 `FLOATING_ISLAND`s at radius `80–160 m`, `y = 45–85 m`, `tier = 4`.
  - Enforce 35 m clear radius around `(0, 0)`, ≥ `28 m` 2D clearance between sea-level POIs, ≥ `20 m` 3D clearance for `FLOATING_ISLAND`s, and BotW `sightlines()` ray checks against POI AABBs.
  - Implement `near_pois(lo, hi, out)` + `skyline()` (`SKY_FROM = 220.0f`, solid monoliths) and simple macro AABB placeholder SDFs inside `add_poi()` so `is_solid()` and `generate_block()` work cleanly end-to-end.
- In `terrain_resources.{h,cpp}`, bind and implement `get_pois()` and update `get_towers()` to wrap `pois`.

- [ ] **Step 4: Build and run `city` tests**

Run: `./addons/dk_voxel/build.sh && ./tests/run.sh city`
Expected: Layout, clearance, sightline, and determinism checks pass (temporarily skip or gate spawn/interior checks until Tasks 3–5 complete, or keep temporary spawn points returning valid spots on POI tops so `city` exits `0 failed`).

- [ ] **Step 5: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp addons/dk_voxel/src/terrain/terrain_resources.h addons/dk_voxel/src/terrain/terrain_resources.cpp tests/test_city.gd
git commit -m "feat(city): replace cluster grid with Wind Waker archipelago layout and get_pois API"
```

---

### Task 3: Five POI Macro SDFs & Solid BotW-Hill Ruined Buildings

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp`
- Test: `tests/test_city.gd`

**Interfaces:**
- Consumes: `CityPOI` structs from Task 2 and `CityMaterial` IDs `0..18` from Task 1.
- Produces: Analytic macro SDF builders `add_solid_building()`, `add_island()`, `add_ship()`, `add_wall()`, `add_floating_island()`, `add_spire()`, and `add_skyline_monolith()` evaluated inside `add_poi(Nearest &n, const CityPOI &poi, const Vec3 &p, float cell)` with far-LOD parity (`cell > 1.5f`).

- [ ] **Step 1: Add failing geometry & far-LOD assertions to `tests/test_city.gd`**

Add checks in `tests/test_city.gd` verifying across seeds:
- **No hollow building interiors:** Sampling interior mid-height points inside `ruin_cluster` and `island` building footprints is solid (`is_solid()` true), confirming solid BotW-hill monoliths.
- **POI altitude & silhouette presence:**
  - `floating_island` has solid voxels near its center and open air `12 m` below its bottom (`bmin.y - 12`).
  - `spire` has solid voxels near `y = 20`, `y = 60`, and near its crown (`bmax.y - 20`).
  - `wall` has solid voxels spanning at least `40 m` horizontally along its long axis at `y = 30`.
  - `ship` has solid hull voxels near `y = 2..10`.
- **Far-LOD solidity:** Expose or verify via `CityTerrainGenerator` (or `VoxelWorld` chunk check) that evaluating `spire`, `wall`, `ship`, and `floating_island` at coarse LODs (`cell = 2.0`, `4.0`) remains solid and never pops to air.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh city`
Expected: FAIL on floating-island air-below / spire / wall / ship macro checks against placeholder boxes.

- [ ] **Step 3: Implement all 6 solid exterior SDF builders in `addons/dk_voxel/src/terrain/city_terrain.cpp`**

Transform `p` into each POI's local yaw frame `(lx, p.y, lz)` and implement chunky (≥ 1.0 m) unenterable SDFs:
- **`add_solid_building()`:** Solid stepped monolith (`CITY_CONCRETE`, `CITY_BRICK`, or `CITY_STEEL` style by hash), noise-broken upper roofline, steel corner pilasters, shallow exterior-only window groove bands (`CITY_CHAR` material tint, no interior cavity), waterline `CITY_BROKEN_CONCRETE` grime.
- **`add_island()`:** Broad tapered seabed-to-surface mound (`CITY_ROCK` cliffs, `CITY_SAND` shoreline near `y = -1..2`, `CITY_OVERGROWTH` / `CITY_CONCRETE` stepped plaza at `y = 2..8`), 1–3 `add_solid_building()` stubs (`y = 10..22`), and a chunky `CITY_TIMBER` dock jutting into the water.
- **`add_ship()`:** Tilted (5°–15° roll/pitch) freighter hull (`36–52 m` long, `12–16 m` beam): tapered bow wedge + flat stern + thick `CITY_RUSTED_STEEL` / `CITY_STEEL` hull walls, `CITY_TIMBER` main deck (`y = 10–14`), aft `CITY_STEEL` bridge superstructure (`y = 18–24`), and chunky bow/stern masts.
- **`add_wall()`:** `60–90 m` long, `10–14 m` thick, `45–65 m` tall `CITY_CONCRETE` + `CITY_BROKEN_CONCRETE` seawall with vertical `CITY_CONCRETE`/`CITY_STEEL` buttress ribs every `14–16 m`, wide walkable battlement crown with crenellated parapets, and 1–2 partial jagged breaches.
- **`add_floating_island()`:** `18–30 m` wide chunk at `y = 45–85 m` with an inverted noise-carved tapered `CITY_ROCK`/`CITY_RUBBLE` underside cone, flat/stepped `CITY_OVERGROWTH` + `CITY_CONCRETE` top plaza, and 1–2 small `add_solid_building()` stubs.
- **`add_spire()`:** `100–120 m` tall tapered `CITY_CONCRETE` core + 4–6 vertical `CITY_STEEL`/`CITY_RUSTED_STEEL` exoskeleton fins, 4–6 cantilevered observation decks at varied heights, upper-altitude `CITY_ICE`/`CITY_PERMAFROST` slick patches (`y > 55`), wide crown platform, and twin `+18 m` antenna masts.
- Far LODs (`cell > 1.5f`) evaluate the same macro silhouettes without fine surface grooves.

- [ ] **Step 4: Build and run `city` tests**

Run: `./addons/dk_voxel/build.sh && ./tests/run.sh city`
Expected: `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.cpp tests/test_city.gd
git commit -m "feat(city): implement solid BotW-hill buildings and five POI macro SDFs"
```

---

### Task 4: PEAK-Style Primitive Scatter Pass (`CityProp`)

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp`
- Test: `tests/test_city.gd`

**Interfaces:**
- Consumes: `CityPOI` and `CityProp` structs from Task 2 and macro SDFs from Task 3.
- Produces: `eval_prop()` and `scatter_poi_props(CityPOI &poi)` in `addons/dk_voxel/src/terrain/city_terrain.cpp`, updating each POI's `props` list and enclosing `bmin`/`bmax` AABB.

- [ ] **Step 1: Write failing scatter safety & determinism tests in `tests/test_city.gd`**

Add assertions to `tests/test_city.gd`:
- Starter foundation clear zone (`y = 3.0` on ring at radius `12..16 m` around `(0, 0)`) has zero solid voxels (no scattered prop leaks into the foundation water ring).
- Player and Core spawn points on the foundation remain unobstructed (`!is_solid(p)`).
- Sightlines from Task 2 still pass after scatter props are applied (testing against `is_solid()` raymarch).

- [ ] **Step 2: Implement `eval_prop()` and `scatter_poi_props()` in `addons/dk_voxel/src/terrain/city_terrain.cpp`**

- **`eval_prop(const CityProp &pr, const Vec3 &p)`:**
  - Early-out if `p` is outside `[pr.bmin - margin, pr.bmax + margin]`.
  - Rotate `p - pr.pos` by `-pr.rot_angle` around `pr.rot_axis` (Rodrigues' formula).
  - Evaluate `OBB`, `CYLINDER`, or `ROCK_BLOB` (ellipsoid + `noise3` displacement scaled by `pr.noise_amp`).
- **`scatter_poi_props(CityPOI &poi)`** (called once per non-skyline POI right after `lay_out()` succeeds, with **zero** climb-path validation):
  - `ISLAND` & `RUIN_CLUSTER`: 8–14 props — tilted concrete slabs leaning on walls, protruding horizontal `CITY_STEEL` girders, `CITY_RUBBLE`/`CITY_ROCK` debris blobs, broken skybridge stubs, `carve = true` corner craters.
  - `SHIP`: 8–12 props — askew shipping containers (`CITY_RUSTED_STEEL`, `CITY_FOAM`, `CITY_RUBBER`), broken steel crane booms, leaning timber/steel ramps, hull breach craters (`carve = true`).
  - `WALL`: 10–16 props — protruding steel catwalk stubs, fallen concrete blocks at the foot, `carve = true` breach notches, battlement winch frames, upper `CITY_ICE`/`CITY_SLUDGE` slick streaks.
  - `FLOATING_ISLAND`: 6–10 props — dangling underside `CITY_STEEL` girders, tilted road slabs jutting off the rim, overturned `CITY_ROCK` chunks.
  - `SPIRE`: 10–16 props — irregular cantilevered steel/concrete decks, broken radar dish slabs, protruding antenna struts, upper-altitude `CITY_ICE` slick patches.
  - Clamp/reject any generated prop whose world AABB would enter `[-18, +18]` XZ around the starter foundation.
  - Expand `poi.bmin` / `poi.bmax` to enclose all additive props; set `far_visible = true` only for large props (`max_extent >= 3.0 m`).
- Integrate `props` into `add_poi()` (additive via `n.add()`, subtractive via `max(local_sd, -d)` on the POI's macro SDF; skip `!far_visible` when `cell > 1.5f`).

- [ ] **Step 3: Build and run `city` tests**

Run: `./addons/dk_voxel/build.sh && ./tests/run.sh city`
Expected: `0 failed`.

- [ ] **Step 4: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.cpp tests/test_city.gd
git commit -m "feat(city): add PEAK-style random exterior primitive scatter pass"
```

---

### Task 5: Tiered Outdoor Spawn Points & Final `test_city.gd` Cleanup

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp`
- Test: `tests/test_city.gd`

**Interfaces:**
- Consumes: Finalized `CityPOI` geometry + scattered `CityProp`s from Tasks 2–4.
- Produces: Outdoor `CityTerrain::spawn_points(kind)` supporting `"player"` (4), `"core"` (1), `"backpack"` (1, on `SPIRE` crown), `"crate_low"`, `"crate_mid"`, `"crate_high"`, `"crate"` (union of all three, ≥ 28), `"drum"` (≥ 6), `"tank"` (≥ 6), `"slab"` (≥ 6).

- [ ] **Step 1: Write failing tiered spawn point assertions in `tests/test_city.gd`**

Update `tests/test_city.gd`:
- Remove obsolete `_entries()` (waterline interior doorways) and `_wear()` (hollow shell wall sampling).
- Assert across all 8 `SEEDS`:
  - `crate_low` ≥ 6, `crate_mid` ≥ 8, `crate_high` ≥ 6, `crate` ≥ 28.
  - `drum` ≥ 6, `tank` ≥ 6, `slab` ≥ 6, `backpack` == 1, `core` == 1, `player` == 4, `nonsense` is empty.
  - Every spawn point satisfies `!g.is_solid(p) and !g.is_solid(p + Vector3(0, 0.8, 0)) and g.is_solid(p - Vector3(0, 1.2, 0))`.
  - The `backpack` point lies inside (or directly atop) the `spire` POI's XZ AABB at high elevation (`y >= spire.aabb.end.y - 30.0`).

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh city`
Expected: FAIL (`crate_low` / `crate_mid` / `crate_high` empty, or old indoor spawn search fails).

- [ ] **Step 3: Implement outdoor surface-scanning `spawn_points()` in `addons/dk_voxel/src/terrain/city_terrain.cpp`**

Implement a helper `place_on_poi(poi, count, min_y, max_y, hash_seed, out)` that samples hashed `(x, z)` columns within `poi.bmin..poi.bmax` and drops downward from `min(max_y, poi.bmax.y + 2.0f)` in `0.5 m` steps to find the first clear standing spot (`!solid(p) && !solid(p + (0, 0.8, 0)) && solid(p - (0, 1.2, 0))`) spaced at least `3.0 m` from previously placed points:
- `crate_low`: `ISLAND` & `RUIN_CLUSTER` POIs.
- `crate_mid`: `SHIP` & `WALL` POIs.
- `crate_high`: `FLOATING_ISLAND` & `SPIRE` POIs.
- `crate`: union of `crate_low` + `crate_mid` + `crate_high`.
- `drum`: `SHIP`, `ISLAND`, and `WALL` POIs.
- `tank`: `WALL`, `FLOATING_ISLAND`, and `SPIRE` POIs.
- `slab`: `ISLAND`, `RUIN_CLUSTER`, and `FLOATING_ISLAND` POIs.
- `backpack`: top crown / highest valid platform of the `SPIRE` (falling back downward from `spire.bmax.y` until found).

- [ ] **Step 4: Build and run `city` tests**

Run: `./addons/dk_voxel/build.sh && ./tests/run.sh city`
Expected: `0 failed` across all 8 seeds.

- [ ] **Step 5: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.cpp tests/test_city.gd
git commit -m "feat(city): add tiered outdoor spawn points across all five POI types"
```

---

### Task 6: Update Archipelago Benchmark, Sync GDD & Full Suite Verification

**Files:**
- Modify: `benchmarks/bench_city.gd:96-120`
- Modify: `docs/design-docs/flooded_city_tower_gdd.md:109-133`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_pois()` from Task 2.
- Produces: Updated archipelago camera tracks in `benchmarks/bench_city.gd` and synced Section 5 in `docs/design-docs/flooded_city_tower_gdd.md`.

- [ ] **Step 1: Update `benchmarks/bench_city.gd` to use `get_pois()` and tour the archipelago**

In `benchmarks/bench_city.gd` (`all_views()`):
- Replace `get_towers()` / `cluster` / `walk inside` camera tracks with:
  - Foundation views toward the first `island`, `ship`, `wall`, `floating_island`, and `spire`.
  - Exterior pan over the first `island` & `ship` deck.
  - High-altitude orbit around a `floating_island` and `wall`.
  - Wide archipelago flight at `r = 95 m, y = 40 m` looking across the basin and Spire.

- [ ] **Step 2: Update Section 5 of `docs/design-docs/flooded_city_tower_gdd.md`**

Update **5. World & Procedural City Design** to document:
- Unenterable, solid, tearable ruined buildings serving as BotW triangle-rule hills/cliffs.
- Wind Waker-style flooded archipelago with wide open-water channels (30–60 m).
- The 5 POI archetypes with their stage and risk/reward roles (Islands, Huge Static Voxel Ships, Huge Walls, Floating Islands, Beacon Spire).
- PEAK-style random exterior scatter ("throw rocks at the wall randomly, then throw other stuff on top") with no designer-verified climb routes.

- [ ] **Step 3: Run the full headless test suite**

Run: `./tests/run.sh`
Expected: Every test script (`city`, `materials`, `engines`, `world`, `creative`) prints `0 failed` and exits `0`.

- [ ] **Step 4: Commit**

```bash
git add benchmarks/bench_city.gd docs/design-docs/flooded_city_tower_gdd.md
git commit -m "docs(gdd): sync archipelago 5-POI city design and update city benchmark"
```
