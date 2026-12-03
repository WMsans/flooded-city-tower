# Detailed 3D POI Architecture & Dense PEAK Scatter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade all ruined buildings and five macro POI archetypes in `CityTerrain` with deep 3D architectural relief (tilted towers, ~2.0 m deep 3D waffle-grid facades, overgrowth drapes), scale PEAK-style thrown-on scatter to 60–140 clustered pieces per POI with per-block prop culling, replace the Brick texture with `Stylized_01_Bricks`, fix Timber's removed texture, and add 5 stylized materials.

**Architecture:** Periodic architectural relief (2 m deep window cavities, wall buttress arches, ship hull strakes/holds, spire truss bays) is evaluated analytically in `city_terrain.cpp` when `cell <= 1.5f` so surfaces stay sharp and far LODs stay fast. Organic/ruined PEAK debris (60–140 overlapping blobs, slabs, girders, rooftop foliage canopies, satellite rocks, and breach carves per POI) is emitted into `CityPOI::props` via cluster anchors and pre-filtered once per 8×8×8 voxel block in `generate_block()` into a `thread_local` active-prop list before the 512-voxel loop.

**Tech Stack:** C++17 (`addons/dk_voxel`, SCons), Godot 4.7 GDScript (`game/materials`, `tests/`), ImageMagick (`magick`/`convert`).

**Spec:** [2026-12-02-poi-detail-and-dense-scatter-design.md](../specs/2026-12-02-poi-detail-and-dense-scatter-design.md)

## Global Constraints

- Only modify project-local files: `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}`, `addons/dk_voxel/src/selftest.cpp`, `game/materials/material_ids.gd`, `game/materials/city_materials.tres`, `game/materials/textures/stylized_bricks/`, `tests/test_materials.gd`, and `tests/test_city.gd`.
- Voxel near-field cell size is `0.5 m`; full 3D architectural relief runs at `cell <= 1.5f`; far LOD (`cell > 1.5f`) preserves macro silhouettes and `far_visible` props only.
- `generate_block(origin, cell, out)` must remain deterministic, thread-safe (`thread_local` scratch), and bit-for-bit identical to `voxel(x, y, z, cell)`.
- Starter foundation clear zone `[-18, +18]` XZ stays empty; sea-level POIs maintain `>= 28 m` 2D gap; Floating Islands maintain `>= 20 m` 3D clearance; BotW sightlines and all outdoor spawn point counts/clearances pass across all 8 test seeds.
- Total material count (`CITY_MATERIALS` / `Mat` / `city_materials.tres`) must stay `<= 32` (24 after adding 5 new materials), with every textured material providing `1024×1024` RGBA8 PNG32 albedo/normal/roughness/ao maps.

## Review Focus

1. **Bit-for-bit block vs. single-voxel equivalence with `noise_amp` props:** Block-level prop culling must include `pr.noise_amp` in its block AABB margin (`cell * 2.0f + pr.noise_amp`), otherwise a noisy `ROCK_BLOB` right on a block boundary will differ between `generate_block()` and `voxel()` -> pinned by `selftest` block-vs-voxel check in Tasks 2 & 5.
2. **Post-scatter AABB ratcheting breaking archipelago clearances:** Calling `try_add()` 100+ times must clamp additive props against the POI's **pre-scatter** `bmin`/`bmax` + fixed slack (not the already-expanded `poi.bmin`/`poi.bmax`), otherwise bounds ratchet outward and violate the `>= 28 m` / `>= 20 m` gap checks -> pinned by `_check_clearances()` across 8 seeds in Task 5.
3. **Tilted building AABB clipping & solid-core checks:** Tilted `RUIN_CLUSTER` towers must pivot near waterline/plaza so `(center.x, 8.0, center.z)` stays solid and `compute_poi_bounds()` pads for tilt overhang so tilted rooftops aren't sliced flat by the POI AABB -> pinned by `_check_poi_geometry()` in Task 3.
4. **Thin-stub core collapse with 2.0 m deep waffle windows:** Narrow building stubs (e.g., 7 m wide on Islands or Floating Islands) must clamp window recess depth to `min(2.0f, min(w, d) * 0.24f)` so the solid `CITY_CHAR` inner core stays `>= 3.0 m` thick and never hollows out -> pinned by `_check_poi_geometry()` in Task 3.
5. **Removed `bricks_wall_02` breaking `Timber` in `city_materials.tres`:** `Timber` must be repointed to an existing 1024×1024 texture (`ground_02`) and `Brick` wired to the newly converted `stylized_bricks` maps, with all 24 materials verified loadable -> pinned by `tests/run.sh materials` in Task 1.

---

### Task 1: Replace Brick Texture, Fix Timber & Add 5 Stylized Materials

**Files:**
- Create: `game/materials/textures/stylized_bricks/stylized_bricks_{albedo,normal,roughness,ao,height}.png`
- Modify: `game/materials/city_materials.tres`
- Modify: `game/materials/material_ids.gd:1-26`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h:12-35`
- Modify: `tests/test_materials.gd:1-45`

**Interfaces:**
- Produces:
  - `CityMaterial` enum values in `addons/dk_voxel/src/terrain/city_terrain.h`: `CITY_MOSS_STONE = 19`, `CITY_CLIFF_ROCK = 20`, `CITY_FOLIAGE = 21`, `CITY_SNOW = 22`, `CITY_WEATHERED_STONE = 23`, `CITY_MATERIALS = 24`.
  - `Mat` constants in `game/materials/material_ids.gd`: `MOSS_STONE := 19`, `CLIFF_ROCK := 20`, `FOLIAGE := 21`, `SNOW := 22`, `WEATHERED_STONE := 23`.
  - 24 `VoxelMaterialDef` entries in `game/materials/city_materials.tres` in exact matching order.

- [ ] **Step 1: Convert `Stylized_01_Bricks` JPEGs to 1024×1024 RGBA8 PNG32**

Convert the 5 maps from `/home/jeremy/Pictures/slops/Materials_Stylized/4k JPEG/Stylized_01_Bricks/` into `game/materials/textures/stylized_bricks/` using ImageMagick with the exact settings from `tools/make_textures.sh` (`-resize 1024x1024! -alpha set -colorspace sRGB -strip PNG32:...`):
- `Stylized_01_Bricks_basecolor.jpg` -> `stylized_bricks_albedo.png`
- `Stylized_01_Bricks_normalOgl.jpg` -> `stylized_bricks_normal.png`
- `Stylized_01_Bricks_roughness.jpg` -> `stylized_bricks_roughness.png`
- `Stylized_01_Bricks_ambientocclusion.jpg` -> `stylized_bricks_ao.png`
- `Stylized_01_Bricks_height.jpg` -> `stylized_bricks_height.png`

Verify each file reports `1024x1024` via `identify`.

- [ ] **Step 2: Update `tests/test_materials.gd` to assert 24 materials (failing test first)**

Update `tests/test_materials.gd`:
- Expect `defs.size() == 24` and `ids.size() == 24`.
- Add `"TIMBER"`, `"MOSS_STONE"`, `"CLIFF_ROCK"`, `"FOLIAGE"`, `"SNOW"`, `"WEATHERED_STONE"` to the `textured` array (so `Timber`'s fixed texture and all 5 new materials are checked for non-null 1024×1024 maps).
- Add `"MOSS_STONE": false, "CLIFF_ROCK": false, "FOLIAGE": true, "SNOW": true, "WEATHERED_STONE": false` to `FLOATS`.

- [ ] **Step 3: Run `tests/run.sh materials` to confirm it fails before implementation**

Run: `./tests/run.sh materials`
Expected: FAIL (`24 materials (19)` and missing Timber texture / new ids).

- [ ] **Step 4: Wire textures & 5 new materials in `city_materials.tres`, `material_ids.gd`, and `city_terrain.h`**

1. In `game/materials/city_materials.tres`:
   - Repoint `Timber` (`id="2"`) ext_resources from removed `bricks_wall_02` to `res://game/materials/textures/ground_02/ground_02_{albedo,ao,normal,roughness}.png` (keeping warm wood `color_a`/`color_b`).
   - Repoint `Brick` (`id="15"`, slot 14) ext_resources from `red_bricks_01` to `res://game/materials/textures/stylized_bricks/stylized_bricks_{albedo,ao,normal,roughness}.png`.
   - Add 5 new `VoxelMaterialDef` sub-resources and append them to `materials`:
     - Slot 19: `Moss stone` (`grass_stones`, `density = 2200.0`, `hardness = 3`, `friction = 0.85`, `pattern_scale = 0.25`)
     - Slot 20: `Cliff rock` (`cliff_01`, `density = 2600.0`, `hardness = 4`, `friction = 0.9`, `pattern_scale = 0.22`)
     - Slot 21: `Foliage` (`ground_foliage_01`, `density = 700.0`, `hardness = 1`, `friction = 0.8`, `pattern_scale = 0.35`, flammable: `chem_ignition_temperature = 240.0`, `chem_burn_duration = 7.0`, `chem_burn_temperature = 650.0`, `chem_fire_spread = 1.0`, `chem_burnt_material = 10`)
     - Slot 22: `Snow` (`snow`, `density = 500.0`, `hardness = 1`, `friction = 0.35`, `pattern_scale = 0.25`, melts: `chem_rest_temperature_enabled = true`, `chem_rest_temperature = -5.0`, `chem_melt_temperature_enabled = true`, `chem_melt_temperature = 5.0`, `chem_melted_material = 6`)
     - Slot 23: `Weathered stone` (`stones_01`, `density = 2400.0`, `hardness = 3`, `friction = 0.85`, `pattern_scale = 0.25`)
2. In `game/materials/material_ids.gd`, add `MOSS_STONE := 19`, `CLIFF_ROCK := 20`, `FOLIAGE := 21`, `SNOW := 22`, `WEATHERED_STONE := 23`.
3. In `addons/dk_voxel/src/terrain/city_terrain.h`, add `CITY_MOSS_STONE`, `CITY_CLIFF_ROCK`, `CITY_FOLIAGE`, `CITY_SNOW`, `CITY_WEATHERED_STONE` before `CITY_MATERIALS`.

- [ ] **Step 5: Import new textures in Godot, rebuild `dk_voxel`, and run `tests/run.sh materials`**

Run: `addons/dk_voxel/build.sh && ./tests/run.sh materials` (run a quick `godot --headless --import` first if Godot needs `.import` files generated for `stylized_bricks`).
Expected: PASS (0 failures, all 24 materials & maps verified).

- [ ] **Step 6: Commit**

```bash
git add game/materials/textures/stylized_bricks game/materials/city_materials.tres game/materials/material_ids.gd addons/dk_voxel/src/terrain/city_terrain.h tests/test_materials.gd
git commit -m "feat(materials): replace brick with Stylized_01_Bricks, fix timber, add 5 POI materials"
```

---

### Task 2: Per-Block Prop Culling & Zero-Copy `near_pois`

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h:64-85`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:554-594, 790-848`
- Test: `addons/dk_voxel/src/selftest.cpp` (existing block-vs-voxel bit-exact test)

**Interfaces:**
- Consumes: `CityPOI`, `CityProp`, `eval_prop()` in `city_terrain.cpp`.
- Produces:
  - `struct ActivePOI { const CityPOI *poi; std::vector<const CityProp *> carves; std::vector<const CityProp *> adds; };` (internal to `city_terrain.cpp`).
  - `void add_poi(Nearest &n, const ActivePOI &ap, const Vec3 &p, float cell)` and point-level overload `void add_poi_point(Nearest &n, const CityPOI &poi, const Vec3 &p, float cell)`.
  - `CityTerrain::near_pois_ptrs(const float lo[2], const float hi[2], std::vector<const CityPOI *> &out, std::vector<CityPOI> &sky_buf) const` (zero-copy for `pois` so `CityPOI::props` vectors are never copied per column).

- [ ] **Step 1: Refactor `near_pois` to avoid copying `CityPOI::props` vectors**

Replace `near_pois(lo, hi, std::vector<CityPOI> &out)` with `near_pois_ptrs(lo, hi, std::vector<const CityPOI *> &out, std::vector<CityPOI> &sky_buf)` that pushes `&p` for overlapping entries in `pois` and appends skyline POIs into `sky_buf` (then pushes pointers to `sky_buf` entries after `sky_buf` is finalized so pointers never invalidate).

- [ ] **Step 2: Add per-block prop pre-filtering in `generate_block()`**

In `city_terrain.cpp`:
- Define `ActivePOI` and `add_poi_active(Nearest &n, const ActivePOI &ap, const Vec3 &p, float cell)` which evaluates the macro POI SDF, then iterates only `ap.carves` and `ap.adds`.
- In `generate_block(origin, cell, out)`:
  - Compute block 3D AABB `[bx0, by0, bz0]..[bx1, by1, bz1]` where `bx0 = origin[0] * cell`, `bx1 = (origin[0] + 7) * cell` (same for Y, Z).
  - Into a `thread_local std::vector<ActivePOI> active` (reusing capacity), add each `const CityPOI *p` in `near` whose `[p->bmin - cell, p->bmax + cell]` overlaps the block AABB.
  - For each prop `pr` in `p->props`: skip if `cell > 1.5f && !pr.far_visible`; compute `const float margin = cell * 2.0f + pr.noise_amp;`; if `[pr.bmin - margin, pr.bmax + margin]` overlaps the block AABB, append `&pr` to `ap.carves` (if `pr.carve`) or `ap.adds`.
  - In the 512-voxel loop, call `voxel_at_active(pos, cell, active)`.
- Keep single-voxel `voxel()`, `solid()`, and `spawn_points()` calling `voxel_at()` with `const std::vector<const CityPOI *> &near` (same macro SDF + prop check).

- [ ] **Step 3: Build and run `selftest` + `tests/run.sh city` to verify bit-for-bit parity**

Run: `addons/dk_voxel/build.sh && ./addons/dk_voxel/build/selftest && ./tests/run.sh city`
Expected: `selftest` PASS (0 mismatches between `generate_block` and `voxel`), `tests/run.sh city` PASS.

- [ ] **Step 4: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp
git commit -m "perf(city): add zero-copy near_pois and per-block CityProp culling"
```

---

### Task 3: Tilted 3D Waffle-Grid Ruined Buildings & Overgrowth Curtains

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:47-134, 155-180, 766-788`
- Test: `tests/test_city.gd`

**Interfaces:**
- Consumes: `CITY_MOSS_STONE`, `CITY_FOLIAGE`, `CITY_WEATHERED_STONE`, `CITY_BRICK`, `CITY_CONCRETE`, `CITY_BROKEN_CONCRETE`, `CITY_STEEL`, `CITY_RUSTED_STEEL`, `CITY_CHAR`, `CITY_OVERGROWTH`.
- Produces:
  - `void add_solid_building(Nearest &n, const Vec3 &lp, float x0, float z0, float x1, float z1, float y0, float roof, uint32_t id, float cell, float max_tilt_rad = 0.34f)` with deterministic tilt around base pivot, ~2.0 m deep 3D waffle-grid window pockets (`cell <= 1.5f`), jagged broken roofline/corners, and physical 3D draping overgrowth curtains.

- [ ] **Step 1: Implement tilted 3D waffle-grid `add_solid_building()`**

In `addons/dk_voxel/src/terrain/city_terrain.cpp`:
- **Tilt transform:** When `max_tilt_rad > 0.01f`, compute a deterministic tilt angle (`0.16f..max_tilt_rad` for ~75% of buildings, `0` for ~25% upright contrast) and tilt azimuth from `id`, pivoting at `(cx, std::max(y0, 0.0f), cz)` (waterline/plaza pivot so the lower core stays anchored at `center` and upper shafts lean dramatically into neighboring towers to form varied triangular silhouettes/gaps!). Transform `lp` by the inverse tilt into building-local `bp`.
- **Macro solid core + setback:** Keep stepped setback at `step_y = y0 + (roof - y0) * 0.65f` and jagged noise-sheared upper roofline (`roof - 5.5f..roof`, plus diagonal shear plane on broken towers).
- **Deep ~2.0 m 3D waffle-grid facade (`cell <= 1.5f`):**
  - Compute `const float depth = std::min(2.0f, std::min(w, d) * 0.24f);` (guarantees ≥ 3.0 m solid core on narrow stubs while giving full **2.0 m deep** recesses on standard towers).
  - Evaluate `core_sd` (inset by `depth` in X and Z, backing material `CITY_CHAR`) and `shell_sd` (full outer extents).
  - Along `bp.y` (above `y0 + 3.0f` and below `roof - 2.0f`): floor period `4.4f`, protruding floor spandrel slab thickness `1.3f`, leaving `3.1f` tall window bands.
  - Along `bp.x` and `bp.z` (inset `1.5f` from corners for bold corner piers): column period `4.0f`, column width `1.2f`, leaving `2.8f` wide window bays.
  - Carve window cavities from `shell_sd` using `std::max(shell_sd, -win_cavity_sd)` where `win_cavity_sd` is negative inside the repeating 3D window bay openings (both X-facing and Z-facing facades, up to `depth` deep), then merge `core_sd` (`CITY_CHAR`) and `carved_shell_sd` (material from 4 styles: `CITY_CONCRETE`, `CITY_BRICK`, `CITY_WEATHERED_STONE`, `CITY_STEEL`, with `CITY_BROKEN_CONCRETE` / `CITY_MOSS_STONE` near waterline and broken rooflines).
- **3D cascading overgrowth curtains:**
  - On upper facades and rooflines (`bp.y > 2.5f`), evaluate a vertically stretched noise drape (`noise3(bp.x * 0.22f, bp.y * 0.05f, bp.z * 0.22f, id + 613u)` biased higher near `roof`). Where it exceeds threshold near the outer shell, add a `~0.4 m` protruding `CITY_OVERGROWTH` / `CITY_FOLIAGE` layer so vines physically drape down across the waffle grid.

- [ ] **Step 2: Update `add_ruin_cluster()`, `compute_poi_bounds()`, and `skyline()` for tilted towers**

- In `add_ruin_cluster()`: position 2–3 towers with varied heights and opposing tilt angles (`max_tilt_rad = 0.42f` ~ 24°) so their SDF union naturally intersects/leans to form dramatic triangular silhouettes and negative-space triangles, while keeping `(center.x, 8.0, center.z)` solid.
- In `compute_poi_bounds()`: pad `RUIN_CLUSTER` and `SKYLINE` XZ bounds for tilt overhang (`pad` scaled so tilted roofs are not sliced flat by the POI AABB); in `skyline()`, expand `gx0..gx1`, `gz0..gz1` by 1 cell so tilted skyline towers crossing a `SKY_PITCH` boundary never clip.
- Ensure `RUIN_CLUSTER` layout radius/gap still passes `fair` across all 8 test seeds (and `SEA_GAP` stays satisfied).

- [ ] **Step 3: Build and run `selftest` + `tests/run.sh city`**

Run: `addons/dk_voxel/build.sh && ./addons/dk_voxel/build/selftest && ./tests/run.sh city`
Expected: PASS across all 8 seeds.

- [ ] **Step 4: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.cpp
git commit -m "feat(city): add tilted 2m-deep 3D waffle-grid buildings and draping overgrowth"
```

---

### Task 4: Layered 3D Architectural Relief for All Five Macro POIs

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:135-327`
- Test: `tests/test_city.gd`

**Interfaces:**
- Consumes: `add_solid_building()` (Task 3) and all 24 `CityMaterial` IDs (Task 1).
- Produces: Upgraded `add_island()`, `add_ship()`, `add_wall()`, `add_floating_island()`, and `add_spire()` with layered 3D architectural relief at `cell <= 1.5f` and clean macro silhouettes at `cell > 1.5f`.

- [ ] **Step 1: Upgrade `add_island()`**

- Replace the single smooth cone with a **2–3 tier stepped seawall plinth** (waterline `CITY_SAND` / `CITY_MOSS_STONE` shore shelf -> stepped `CITY_CLIFF_ROCK` / `CITY_ROCK` cliff wall with angular crag noise -> `CITY_WEATHERED_STONE` / `CITY_CONCRETE` & `CITY_OVERGROWTH` plaza terraces).
- Upgrade the timber dock with chunky vertical pilings (`CITY_TIMBER` descending to `BED`) and flanking broken concrete seawall quay blocks.
- Place 1–3 detailed tilted/upright `add_solid_building()` towers (`max_tilt_rad = 0.34f`) on the plaza.

- [ ] **Step 2: Upgrade `add_ship()`**

- Add horizontal hull strake/rib relief along the outer hull (`cell <= 1.5f`), waterline `CITY_RUSTED_STEEL` / `CITY_SLUDGE` crust, and raised bow forecastle deck.
- Carve 2 shallow (`2.0 m` deep) recessed midship cargo hold wells framed by raised `CITY_STEEL` coaming rims (keeping hull solid below `deck_y - 2.0f`, so `(shc.x, 4.0, shc.z)` stays solid and midship deck stays open above).
- Upgrade the aft bridge into a **2-tier stepped superstructure** with overhanging bridge wings, a **recessed 3D bridge window band** (`1.2 m` deep, `CITY_CHAR` backed), a chunky cylindrical **smokestack** (`CITY_RUSTED_STEEL`), and an upper radar mast.
- Add a cross-yard and angled boom arm to the foremast.

- [ ] **Step 3: Upgrade `add_wall()`**

- Between the vertical buttress ribs (every `14–15 m`), carve **`1.8 m` deep recessed vertical arched bays** (`cell <= 1.5f`) into both wall faces (keeping the inner wall core thick and solid so `best_span >= 40 m` at `y = 30` passes easily!).
- Add a protruding mid-height concrete/steel **maintenance walkway ledge** (`~1.6 m` proud) and horizontal conduit ribs along the wall faces.
- Add 2 protruding fortified **gatehouse / watchtower bastions** rising `6–8 m` above `crown_y` (using `CITY_WEATHERED_STONE` / `CITY_CONCRETE` with crenellated tops), placed symmetrically outside the breach notch.
- Drape `CITY_MOSS_STONE` / `CITY_OVERGROWTH` down from the battlements and waterline.

- [ ] **Step 4: Upgrade `add_floating_island()`**

- Replace the smooth inverted cone with **stratified rock strata** (stepped horizontal cliff ledges + angular crag noise in `CITY_CLIFF_ROCK` / `CITY_ROCK` / `CITY_RUBBLE`) so the underside reads as a torn-out geological chunk.
- Add an overhanging broken concrete highway/plaza deck slab with raised jersey-barrier curbs on top, plus a tilted waffle-grid `add_solid_building()` stub (`max_tilt_rad = 0.24f`) and `CITY_OVERGROWTH` / `CITY_FOLIAGE` rim.
- Keep underside corners tapered and rim unclipped inside `poi.bmin`/`poi.bmax` (matching `_check_poi_geometry`).

- [ ] **Step 5: Upgrade `add_spire()`**

- Chamfer the main shaft into an octagonal profile and carve **`1.2 m` deep recessed vertical truss bays** (`cell <= 1.5f`) along the shaft faces between the 4 heavy steel exoskeleton ribs.
- Add protruding horizontal **mechanical collar rings** every `14 m` up the shaft.
- Upgrade the 5 cantilevered observation decks with raised parapet lips and underside diagonal support brackets.
- Add perimeter crenellations/parapets to the crown platform, twin steel masts with 3 horizontal cross-braces, and upper-altitude `CITY_ICE` / `CITY_SNOW` / `CITY_PERMAFROST` crusts above `y = 55 m`.

- [ ] **Step 6: Build and run `selftest` + `tests/run.sh city`**

Run: `addons/dk_voxel/build.sh && ./addons/dk_voxel/build/selftest && ./tests/run.sh city`
Expected: PASS across all 8 seeds.

- [ ] **Step 7: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.cpp
git commit -m "feat(city): add layered 3D architectural relief to islands, ships, walls, floating islands, and spire"
```

---

### Task 5: Dense PEAK-Style Clustered Thrown-On Scatter (60–140 Props/POI) & Verification

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:369-552`
- Modify: `tests/test_city.gd:194-213`

**Interfaces:**
- Consumes: `ActivePOI` per-block prop culling (Task 2), all 24 `CityMaterial` IDs (Task 1), upgraded POI macro shapes (Tasks 3–4).
- Produces: Dense clustered `scatter_poi_props()` emitting 60–140 overlapping `CityProp` pieces per POI, verified by `_check_scatter()` (`>= 40` props per POI) and all clearance/sightline/spawn/selftest gates.

- [ ] **Step 1: Update `tests/test_city.gd` scatter threshold to `>= 40` (failing test first)**

In `tests/test_city.gd` (`_check_scatter`):
- Raise `int(p.get("prop_count", 0)) < 6` to `int(p.get("prop_count", 0)) < 40` with message `"every POI has >= 40 PEAK scattered props (%d missing)"`.

- [ ] **Step 2: Run `tests/run.sh city` to verify the new scatter test fails**

Run: `./tests/run.sh city`
Expected: FAIL (`every POI has >= 40 PEAK scattered props`).

- [ ] **Step 3: Rewrite `scatter_poi_props()` with PEAK-style dense multi-blob clusters**

In `addons/dk_voxel/src/terrain/city_terrain.cpp`:
- Snapshot `const Vec3 macro_bmin = poi.bmin, macro_bmax = poi.bmax;` at the start of `scatter_poi_props()` and clamp additive props in `try_add()` against `macro_bmin - pad .. macro_bmax + pad` (`pad = 1.8f`) so bounds never ratchet past the `>= 28 m` / `>= 20 m` clearance margins.
- Update `finalize_prop_bounds()` so `pr.far_visible = max_ext >= 3.2f`.
- Add a helper `emit_cluster(anchor_local, blob_count, spread, ...)` that throws 3–6 overlapping `ROCK_BLOB` / `OBB` / `CYLINDER` pieces tightly around each anchor with varied scales (`0.8–3.2 m` half-extents) and random tilts, creating PEAK's packed, gnarled cliff-and-debris silhouettes:
  - **`ISLAND` (target 70–95 props):** Coastal cliff `CITY_CLIFF_ROCK` / `CITY_ROCK` / `CITY_MOSS_STONE` blob clusters ringing the plinth, building-base rubble skirts (`CITY_BROKEN_CONCRETE` / `CITY_RUBBLE`), tilted slabs & protruding girders, **rooftop & plaza voxel tree/bush canopies** (`CITY_TIMBER` trunk + 3–4 overlapping `CITY_FOLIAGE` / `CITY_OVERGROWTH` blobs), and corner carves.
  - **`RUIN_CLUSTER` (target 60–85 props):** Dense waterline shattered-concrete rubble skirts, leaning broken slabs & steel beams, rooftop voxel foliage/tree clusters, and jagged corner/facade carves (keeping main waffle-grid faces readable).
  - **`SHIP` (target 55–75 props):** Stacked/tilted shipping container clusters on deck (`CITY_RUSTED_STEEL`, `CITY_FOAM`, `CITY_RUBBER`), broken crane booms & timber ramps, waterline barnacle/sludge/rock crust blobs, and hull breach carves.
  - **`WALL` (target 100–140 props):** Dense waterline rubble-cliff blob clusters along both faces (`CITY_CLIFF_ROCK` / `CITY_BROKEN_CONCRETE` / `CITY_MOSS_STONE`), localized vertical climb-crust blob chains hugging buttresses, protruding catwalk/pipe stubs, upper `CITY_ICE` / `CITY_SLUDGE` patches, and breach scar carves (leaving recessed arched bays & gatehouses readable).
  - **`FLOATING_ISLAND` (target 65–90 props):** Dense overlapping `CITY_CLIFF_ROCK` / `CITY_ROCK` / `CITY_RUBBLE` blobs packing the tapered underside, dangling `CITY_RUSTED_STEEL` girders/pipes, broken rim road slabs, rooftop foliage blobs, and 3–5 small orbiting satellite rock chunks inside the padded envelope.
  - **`SPIRE` (target 80–110 props):** Dense base rubble skirt, clustered mechanical drums/radar pods & steel struts around collars, localized rock/concrete climb-blobs on the lower shaft, and dense upper `CITY_ICE` / `CITY_SNOW` climb-crust clusters above `y = 55 m`.

- [ ] **Step 4: Build and run full verification suite**

Run: `addons/dk_voxel/build.sh && ./addons/dk_voxel/build/selftest && ./tests/run.sh materials && ./tests/run.sh city`
Expected:
- `selftest`: PASS (bit-for-bit `generate_block` == `voxel`, all material IDs `< CITY_MATERIALS`).
- `tests/run.sh materials`: PASS (24 materials).
- `tests/run.sh city`: PASS across all 8 seeds (all POIs `>= 40` props, clearances, sightlines, geometry, far LOD, spawns, determinism).

- [ ] **Step 5: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.cpp tests/test_city.gd
git commit -m "feat(city): scale PEAK scatter to 60-140 clustered props per POI"
```
