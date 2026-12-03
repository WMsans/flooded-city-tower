# BotW Building-Triangle Massifs & Hide-and-Reveal Archipelago Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add broad multi-building ruined triangle massifs (`RUIN_MASSIF`), expand the playable archipelago to ~280 m, and enforce strict *Breath of the Wild* hide-and-reveal sightlines so the player is not overwhelmed by seeing every POI at once.

**Architecture:** Extend `dkv::CityTerrain` (`city_terrain.{h,cpp}`) with a new `CityPOI::RUIN_MASSIF` kind whose 5–7 stepped leaning towers are computed by a single deterministic helper `massif_towers(poi)` shared by both SDF evaluation (`add_ruin_massif`) and ray occlusion (`sightlines`). Expand `lay_out()` to ~280 m (`SKY_FROM = 340 m`) placing `RUIN_MASSIF` ridges first and biasing Ships, outer Islands, Huge Walls, and Floating Islands into their angular shadows, while preserving `RUIN_CLUSTER` and all 5 macro POI archetypes.

**Tech Stack:** C++17 (`dk_voxel` GDExtension, built via `addons/dk_voxel/build.sh`), Godot 4 GDScript (`tests/test_city.gd`, run via `tests/run.sh city`).

**Spec:** [docs/superpowers/specs/2026-12-02-botw-triangle-massifs-design.md](../specs/2026-12-02-botw-triangle-massifs-design.md)

## Global Constraints

- Only edit project-local files: `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}`, `addons/dk_voxel/src/terrain/terrain_resources.cpp`, `addons/dk_voxel/src/selftest.cpp`, `tests/test_city.gd`, and `docs/design-docs/flooded_city_tower_gdd.md`.
- Keep `CityPOI::RUIN_CLUSTER` (2–3 per seed) and all 5 macro POI archetypes (`ISLAND` 3–4, `SHIP` 2–3, `WALL` 2, `FLOATING_ISLAND` 3–4, `SPIRE` 1) intact alongside `RUIN_MASSIF` (3–4 per seed).
- Starter foundation clear zone `[-18, +18]` XZ (`FOUNDATION_CLEAR = 35 m`) stays completely empty.
- Post-scatter clearances: `>= 28 m` 2D water gap between all distinct sea-level POIs (including `RUIN_MASSIF`), `>= 20 m` 3D gap for Floating Islands.
- `generate_block()` must remain pure, thread-safe, and bit-for-bit identical to `voxel()`.
- All existing spawn contracts (`player` 4, `core` 1, `backpack` 1 on Beacon Spire, `crate >= 28`, `crate_low >= 6`, `crate_mid >= 8`, `crate_high >= 6`, `drum >= 6`, `tank >= 6`, `slab >= 6`, outdoor floor/headroom clearance, zero cross-kind overlap) must pass.

## Review Focus

- **C++ vs. Godot sightline agreement on massif flanks:** `sightlines()` must occlude against `massif_towers()` sub-AABBs (inset slightly to solid cores) rather than the full rectangular `poi.bmin..bmax` so C++ does not falsely count flank-visible POIs as occluded when `tests/test_city.gd` ray-marches `g.is_solid()`. Pinned in Task 2 (`selftest.cpp`) and Task 3 (`tests/test_city.gd`).
- **Post-scatter clearance safety on wide 60–86 m massifs:** 85–125 PEAK props on a rotated massif must stay clamped inside the scatter envelope so worst-case diagonal post-scatter bounds never breach the 28 m 2D / 20 m 3D gaps. Pinned in Task 2 (200-seed `bad_post_gap == 0` in `selftest.cpp`) and Task 3 (`_check_clearances()`).
- **Far-LOD massif silhouettes & block/voxel parity:** `add_ruin_massif()` must render its stepped towers cleanly at `cell = 2.0, 4.0` and match `voxel()` bit-for-bit. Pinned in Task 1 & Task 2 (`selftest.cpp` at `cell = 0.5f` and `2.0f`) and Task 3 (`is_solid_lod` in `test_city.gd`).
- **3,000-seed layout reliability (`unfair == 0`):** Expanding to ~280 m with 3–4 wide massifs and strict occlusion caps must still converge within `ATTEMPTS = 256` on every seed. Pinned in Task 2 (`selftest.cpp` 3,000-seed loop).
- **Safe spawns on tilted massif ledges:** Adding 1 `slab` and 1 `crate_low` per `RUIN_MASSIF` must pass outdoor clearance and cross-kind separation checks. Pinned in Task 3 (`_check_spawns()` in `test_city.gd`).

---

### Task 1: Add `RUIN_MASSIF` POI Kind, Triangular Multi-Building Geometry, and PEAK Scatter

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h:55-67`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:48-63`, `276-288`, `730-975`, `980-998`, `1395-1430`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.cpp:81-91`
- Test: `addons/dk_voxel/src/selftest.cpp:354-405`

**Interfaces:**
- Consumes: `add_solid_building(...)`, `compute_poi_bounds(CityPOI &)`, `scatter_poi_props(CityPOI &, uint32_t)` in `city_terrain.cpp`.
- Produces:
  - `CityPOI::RUIN_MASSIF` enum value in `city_terrain.h`
  - `poi_kind_name(CityPOI::RUIN_MASSIF) -> StringName("ruin_massif")` in `terrain_resources.cpp`
  - `struct MassifTower { float x0, z0, x1, z1, roof, max_tilt; uint32_t id; bool lean_inward; };`
  - `std::vector<MassifTower> massif_towers(const CityPOI &poi)` in `city_terrain.cpp` (used by Task 2's `sightlines()`)
  - `void add_ruin_massif(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell)` wired into `eval_poi_macro()`

- [ ] **Step 1: Add `CityPOI::RUIN_MASSIF` and map it in `terrain_resources.cpp`**

In `addons/dk_voxel/src/terrain/city_terrain.h`, add `RUIN_MASSIF` to `CityPOI::Kind` (between `RUIN_CLUSTER` and `SKYLINE`).
In `addons/dk_voxel/src/terrain/terrain_resources.cpp`, add `case dkv::CityPOI::RUIN_MASSIF: return StringName("ruin_massif");` to `poi_kind_name()`.

- [ ] **Step 2: Implement `massif_towers()` and `add_ruin_massif()` in `city_terrain.cpp`**

In `addons/dk_voxel/src/terrain/city_terrain.cpp`:
1. In `compute_poi_bounds(CityPOI &poi)`: set `pad = 4.5f` and `y_pad_hi = 3.0f` for `CityPOI::RUIN_MASSIF`.
2. Define `MassifTower` and `std::vector<MassifTower> massif_towers(const CityPOI &poi)` returning 5–7 deterministic local-space towers along local X (`[-hx, +hx]`) with a stepped triangular mountain profile:
   - 2 central peak towers near `x = 0` (`w, d = 12–16 m`, height `88–100%` of `poi.roof_y`, `max_tilt = 0.24–0.32 rad`, leaning inward toward `(0, 0)`).
   - 2 mid-shoulder towers at `x ≈ ±0.34 * hx` (`w, d = 10–14 m`, staggered in Z by `±3–5 m`, height `58–78%` of `poi.roof_y`, `max_tilt = 0.26–0.38 rad`, leaning inward).
   - 2–3 outer flank towers at `x ≈ ±0.66..0.80 * hx` (`w, d = 9–12 m`, staggered in Z, height `34–54%` of `poi.roof_y`, `max_tilt = 0.28–0.42 rad`, leaning inward).
3. Implement `add_ruin_massif(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell)`:
   - Shared stepped craggy rubble/cliff skirt: elliptical/box base rising from `BED` to `y = 6.5–9.0 m` near `|lp.x| < hx * 0.45` and stepping down to `y = 1.8–3.5 m` toward the flanks, with 3D crag noise (`cell <= 2.5f`), textured with `CITY_CLIFF_ROCK`, `CITY_MOSS_STONE`, `CITY_BROKEN_CONCRETE`, and `CITY_RUBBLE`.
   - Loop over `massif_towers(poi)` and call `add_solid_building(n, lp, t.x0, t.z0, t.x1, t.z1, BED, t.roof, t.id, cell, t.max_tilt, t.lean_inward)` (works at both near-field `0.5 m` and far-LOD `cell > 1.5f`).
4. Wire `case CityPOI::RUIN_MASSIF: add_ruin_massif(local, poi, lp, cell); break;` into `eval_poi_macro()`.

- [ ] **Step 3: Add dense PEAK scatter (85–125 props) and ledge spawns for `RUIN_MASSIF`**

In `addons/dk_voxel/src/terrain/city_terrain.cpp`:
1. In `scatter_poi_props()`: add a `else if (poi.kind == CityPOI::RUIN_MASSIF)` branch emitting 85–125 overlapping props (all clamped via `try_add()` within the scatter envelope):
   - Waterline rubble-cliff `ROCK_BLOB` clusters along both broadside faces and flanks (`~12 clusters × 4 = 48 blobs`, `CITY_CLIFF_ROCK` / `CITY_MOSS_STONE` / `CITY_BROKEN_CONCRETE`).
   - Rooftop `CITY_FOLIAGE` / `CITY_OVERGROWTH` canopy clusters on top of each tower in `massif_towers(poi)` (`~6 towers × 4 = 24 blobs`).
   - Leaning concrete slabs and rusted steel girders wedged in the valleys between towers (`~18 OBB/CYLINDER props`, `CITY_BROKEN_CONCRETE` / `CITY_RUSTED_STEEL` / `CITY_STEEL`).
   - Occasional outer-flank corner carves (`4–6 ROCK_BLOB carves`, kept away from the central peak).
2. In `spawn_points()`:
   - Include `CityPOI::RUIN_MASSIF` in `crate_low` (`place_on_poi(p, 1, 2.0f, p.roof_y * 0.55f, 13u, dst)`).
   - Include `CityPOI::RUIN_MASSIF` in `slab` (`place_on_poi(p, 1, 2.0f, p.roof_y * 0.55f, 91u, out, 3)`).

- [ ] **Step 4: Build `dk_voxel` and run C++ selftest to verify clean compilation and zero regressions**

Run: `addons/dk_voxel/build.sh`
Expected: Builds cleanly and `selftest` passes with exit code 0.

- [ ] **Step 5: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp addons/dk_voxel/src/terrain/terrain_resources.cpp
git commit -m "feat(city): add RUIN_MASSIF multi-building triangle SDF and PEAK scatter"
```

---

### Task 2: Expand Playable Basin (~280 m), Pocket-Based `lay_out()`, and Strict BotW `sightlines()`

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:15-25`, `1058-1220`
- Modify: `addons/dk_voxel/src/selftest.cpp:354-430`

**Interfaces:**
- Consumes: `CityPOI::RUIN_MASSIF`, `massif_towers(const CityPOI &)` from Task 1.
- Produces:
  - Updated `CityTerrain::lay_out(uint32_t attempt)` placing 3–4 `RUIN_MASSIF` ridges + all 5 POI archetypes + 2–3 `RUIN_CLUSTER`s across `r = 56–265 m` (`SKY_FROM = 340.0f`, `SKY_PITCH = 56.0f`).
  - Updated `CityTerrain::sightlines()` enforcing strict BotW hide-and-reveal using accurate `massif_towers()` sub-AABB occlusion.

- [ ] **Step 1: Update `selftest.cpp` with `RUIN_MASSIF` count and far-LOD parity assertions**

In `addons/dk_voxel/src/selftest.cpp` (around lines 355–405):
1. Count `massifs` (`p.kind == CityPOI::RUIN_MASSIF`) and assert `CHECK(massifs >= 3 && massifs <= 4, "seed %u: %d ruin massifs", seed, massifs);`.
2. Add a far-LOD (`cell = 2.0f`) `generate_block()` == `voxel()` parity check on blocks intersecting each `RUIN_MASSIF` to pin far-LOD consistency.

- [ ] **Step 2: Run build + selftest to verify the new massif count check fails before `lay_out()` is updated**

Run: `addons/dk_voxel/build.sh`
Expected: FAIL on `0 ruin massifs`.

- [ ] **Step 3: Implement expanded ~280 m pocket-based `lay_out()` and triangular-occlusion `sightlines()` in `city_terrain.cpp`**

In `addons/dk_voxel/src/terrain/city_terrain.cpp`:
1. Update horizon constants: `SKY_FROM = 340.0f`, `SKY_PITCH = 56.0f`.
2. Rewrite `CityTerrain::lay_out(uint32_t attempt)` in pocket-based order:
   - **1. Beacon Spire (1):** `r = 225–265 m`, `size = 16–18 m`, `base_y = BED`, `height = 135–155 m`.
   - **2. `RUIN_MASSIF` (3–4):** `r = 78–132 m`, `size.x = 60–86 m`, `size.z = 26–36 m`, `base_y = BED`, `height = 62–82 m` (`roof_y = 48–68 m`), `tangent_yaw = true`. Distribute across compass sectors leaving one open foreground corridor (`~60°–90°`) for the starter Island. Record each massif's azimuth `massif_angles[]`.
   - **3. Islands (3–4):**
     - Slot 0 (foreground early Island): placed in the open corridor at `r = 56–88 m`, `size = 24–34 m`, `height = 28–36 m`.
     - Slots 1..N-1 (outer hidden Islands): placed at `r = 150–225 m`, biased around `massif_angles[i % massif_count]` (`±0.28 rad` jitter) so they sit in the angular shadows behind the massifs.
   - **4. Huge Static Voxel Ships (2–3):** `r = 150–230 m`, `size = 38–50 × 12–16 m`, `base_y = -4 m`, `height = 22–28 m`, biased around `massif_angles[(i + 1) % massif_count]` (`±0.30 rad` jitter).
   - **5. `RUIN_CLUSTER` (2–3):** `r = 95–215 m`, `size = 20–28 m`, `base_y = BED`, `height = 38–56 m`.
   - **6. Huge Walls (2):** `r = 215–265 m`, `size = 64–86 × 10–14 m`, `base_y = BED`, `height = 62–78 m`, `tangent_yaw = true`, biased behind two distinct `massif_angles[]`.
   - **7. Floating Islands (3–4):** `r = 140–245 m`, `size = 20–28 m`, `base_y = 48–72 m`, `height = 14–18 m`, biased behind `massif_angles[]`.
3. Update `CityTerrain::sightlines()`:
   - Add helper `crosses_poi(const Vec3 &a, const Vec3 &b, const CityPOI &p)`:
     - For `p.kind != CityPOI::RUIN_MASSIF`: return `crosses_aabb(a, b, p.bmin, p.bmax)`.
     - For `p.kind == CityPOI::RUIN_MASSIF`: test `crosses_aabb(a, b, p.bmin, p.bmax)` as a quick broad-phase; if hit, transform `(a, b)` into `p`'s local space (inverse `yaw` around `p.center`) and test against each tower's inset solid local AABB `[t.x0 + 0.5, BED, t.z0 + 0.5]..[t.x1 - 0.5, t.roof - 2.0, t.z1 - 0.5]` from `massif_towers(p)` plus the central rubble skirt box `[-hx * 0.85, BED, -hz * 0.85]..[hx * 0.85, 3.5, hz * 0.85]`. Return true if any tower/skirt box is hit.
   - Enforce strict BotW hide-and-reveal rules:
     - From foundation `eye = (0, FOUNDATION_TOP + 1.7f, 0)`:
       - `spire` is visible.
       - `seen_islands >= 1`.
       - Total visible non-massif POIs (`ISLAND`, `SHIP`, `WALL`, `FLOATING_ISLAND`, `RUIN_CLUSTER`, `SPIRE`) `<= 5`.
       - Total occluded non-massif POIs `>= (total_non_massif + 1) / 2` (at least 50%), with at least `1` occluded `SHIP` and at least `1` occluded `ISLAND`.
     - From the top of every `ISLAND` and `SHIP`, `spire` is visible.
     - Per-massif reveal: from the peak of **each `RUIN_MASSIF`** (`Vec3(p.center.x, p.roof_y + 2.0f, p.center.z)`), at least `1` POI that was occluded from `eye` is visible; and across all `RUIN_MASSIF` peaks + visible foreground `ISLAND`(s) combined, at least `2` distinct previously-occluded POIs are visible.

- [ ] **Step 4: Build `dk_voxel` and run C++ selftest (including 3,000-seed fairness & 200-seed clearance gates)**

Run: `addons/dk_voxel/build.sh`
Expected: PASS — `0 unfair` across 3,000 seeds, `0 bad_post_gap` across 200 seeds, bit-for-bit block/voxel parity at `0.5f` and `2.0f`.

- [ ] **Step 5: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.cpp addons/dk_voxel/src/selftest.cpp
git commit -m "feat(city): expand basin to 280m with BotW massif pockets and hide-and-reveal sightlines"
```

---

### Task 3: Update `tests/test_city.gd`, Sync GDD Section 5, and Run Full Verification

**Files:**
- Modify: `tests/test_city.gd:15-35`, `114-193`
- Modify: `docs/design-docs/flooded_city_tower_gdd.md:109-132`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_pois()` returning `&"ruin_massif"` entries and updated hide-and-reveal layouts from Tasks 1–2.
- Produces: Passing `tests/run.sh city` suite and up-to-date GDD Section 5.

- [ ] **Step 1: Update `tests/test_city.gd` for `ruin_massif` counts, geometry, and strict BotW hide-and-reveal sightlines**

In `tests/test_city.gd`:
1. In `_run()`: filter `var massifs := _by_kind(pois, &"ruin_massif")` and assert `check(massifs.size() >= 3 and massifs.size() <= 4, "3-4 ruin massifs (%d)" % massifs.size())`. Pass `massifs` to `_check_sightlines()` and `_check_poi_geometry()`.
2. In `_check_poi_geometry()`: for each `m` in `massifs`, assert:
   - Central core is solid (`g.is_solid(Vector3(c.x, 16.0, c.z))`).
   - Far-LOD solid (`g.is_solid_lod(Vector3(c.x, 16.0, c.z), 2.0) and g.is_solid_lod(Vector3(c.x, 16.0, c.z), 4.0)`).
   - Triangular stepped profile: at least 2 of the 4 outer top AABB corners `(b.position.x + 1.0, b.end.y - 2.0, b.position.z + 1.0)` etc. are air (not a flat-topped rectangular block).
3. In `_check_sightlines()`: replace the old "foundation sees every tier" checks with strict BotW hide-and-reveal checks using `_shows(eye, p.aabb)`:
   - `check(_shows(eye, spire.aabb), "foundation sees beacon spire")`
   - `check(seen_islands >= 1, "foundation sees >= 1 early island (%d)" % seen_islands)`
   - Count `seen_non_massif` across `islands + ships + walls + floats + ruins + [spire]`:
     - `check(seen_non_massif <= 5, "foundation sees <= 5 non-massif POIs (%d)" % seen_non_massif)`
     - `check(occluded_non_massif * 2 >= total_non_massif, "foundation has >= 50%% non-massif POIs occluded (%d/%d)" % [occluded_non_massif, total_non_massif])`
     - `check(occluded_ships >= 1 and occluded_islands >= 1, "at least 1 ship and 1 island occluded from foundation")`
   - Reveal check: from each massif peak `Vector3(m.center.x, m.aabb.end.y + 1.7, m.center.z)`, at least 1 occluded POI is revealed; and across all massif peaks + visible foreground islands combined, at least 2 distinct occluded POIs are revealed.
   - Macro navigation: every Island and Ship sees the Beacon Spire from its top corners.

- [ ] **Step 2: Run `tests/run.sh city` to verify all 8 seeds pass**

Run: `tests/run.sh city`
Expected: PASS across all 8 seeds (`[-1, 0, 7, 2147483648, 12345, 99, 4, 31337]`) with 0 failures.

- [ ] **Step 3: Sync GDD Section 5 in `docs/design-docs/flooded_city_tower_gdd.md`**

Update Section 5 ("World & Procedural City Design") in `docs/design-docs/flooded_city_tower_gdd.md` to document:
- Multi-building ruined triangle massifs (`RUIN_MASSIF`) serving as BotW's large occluding mountains alongside medium `RUIN_CLUSTER` hills.
- The expanded ~280 m flooded archipelago basin with distinct hidden bays.
- Strict BotW hide-and-reveal sightlines (Beacon Spire + 1–2 early targets visible from start; most Ships, Walls, outer Islands, and Floating Islands revealed by sailing around or climbing the building-triangles).

- [ ] **Step 4: Run full test verification**

Run: `tests/run.sh city` and `addons/dk_voxel/build.sh`
Expected: Both pass with 0 failures.

- [ ] **Step 5: Commit**

```bash
git add tests/test_city.gd docs/design-docs/flooded_city_tower_gdd.md
git commit -m "test(city): verify BotW triangle massifs and hide-and-reveal sightlines; sync GDD"
```
