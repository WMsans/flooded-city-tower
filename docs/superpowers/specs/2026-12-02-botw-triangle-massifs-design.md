# BotW Building-Triangle Massifs & Hide-and-Reveal Archipelago — Design

Source: [2026-12-02-archipelago-poi-city-design.md](2026-12-02-archipelago-poi-city-design.md), [2026-12-02-poi-detail-and-dense-scatter-design.md](2026-12-02-poi-detail-and-dense-scatter-design.md), reference image (clustered leaning ruined skyscrapers forming mountain-sized triangles over water), and the design conversation on 2026-12-02.
**(user)** marks what the creator decided. **(my call)** marks what the author filled in; every one is open to correction.

## 1. Intent and Why

The 3D POI relief and dense PEAK scatter made individual landmarks much more appealing to explore, but from the starter foundation (and most vantage points) **too many points of interest are visible at once**, easily overwhelming the player **(user)**.

Two things in the current generator cause this:
1. All 13–17 POIs sit in a compact open-water radial bowl (`52–190 m` radius) with `32.5 m` water gaps, and `RUIN_CLUSTER` is only 2–3 narrow towers (`20–28 m` wide) — too small to hide anything behind it.
2. `CityTerrain::sightlines()` and `tests/test_city.gd` actively *require* seeing `>= 2` Islands, `>= 1` Ship, `>= 1` Wall, `>= 1` Floating Island, and the Beacon Spire simultaneously from `(0, 3.7, 0)`.

This upgrade applies *Breath of the Wild*'s **Triangle Rule** ("blocking & revealing") **(user)**:
- **Buildings as giant triangles:** Introduce broad multi-building ruined massifs (`RUIN_MASSIF`) — 5–7 closely packed leaning waffle-grid towers stepping down from a tall central peak to shorter flanks over a shared craggy rubble skirt, matching the reference image **(user)**.
- **Strict BotW hide-and-reveal:** From the starter foundation, these building-triangle ridges hide most of the archipelago, leaving only the Beacon Spire peeking above the skyline plus 1–2 immediate early targets and inviting open-water channels **(user)**. Sailing around a massif or climbing a ridge reveals hidden bays containing Ships, outer Islands, Huge Walls, and Floating Islands.
- **Expanded basin (~260–300 m radius):** Gives broad building-triangles room to occlude pockets behind them while preserving navigable Wind Waker water channels **(user)**.
- **Keep `RUIN_CLUSTER` intact:** Existing 3-tower leaning `RUIN_CLUSTER`s remain as medium-scale building triangles alongside all five macro POI archetypes **(user)**.

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
1. **New `RUIN_MASSIF` macro POI type (3–4 per seed):** Wide (`60–86 m`), tall (`48–68 m` peak) triangular mountain ridges built from 5–7 clustered leaning waffle-grid buildings + stepped rubble/cliff skirt + lush rooftop foliage & dense PEAK scatter **(user)**.
2. **Preserve `RUIN_CLUSTER` (2–3 per seed) & all 5 POI archetypes:** Islands (3–4), Ships (2–3), Huge Walls (2), Floating Islands (3–4), and Beacon Spire (1) all remain live in every seed **(user)**.
3. **Expanded playable archipelago (~260–300 m radius, `SKY_FROM = 340 m`):** Keeps `>= 28 m` sea-level water channels and `>= 20 m` 3D floating-island clearance while giving triangles space to carve distinct hidden bays **(user)**.
4. **Strict BotW hide-and-reveal sightlines:** From the starter foundation (`y = 3.7 m`), the Beacon Spire and at least 1 early Island are visible, **at most 5 non-massif POIs total** are visible, and **at least 50% of all non-massif POIs** are actively occluded behind terrain/massifs until the player sails around or climbs up.
5. **Fast generation, far-LOD silhouettes, & determinism:** Per-block prop culling and far-LOD simplification keep p99 `<= 16.7 ms` at 1080p; `generate_block()` remains pure and bit-for-bit identical to `voxel()`.

### Non-Goals
- Enterable building interiors or climb-path verification.
- Removing or merging `RUIN_CLUSTER` or any of the 5 macro POI types **(user)**.
- Adding new voxel material IDs or changing `VoxelWorld`'s streaming/LOD architecture.

### Anti-Goals
- Walling the starter foundation inside a closed 360° ring with no open-water sailing channels or immediate early destination.
- Building `RUIN_MASSIF` as a single giant rectangular block instead of a stepped, multi-tower triangular silhouette with leaning towers, rooftop canopies, and rubble skirts.
- Checking occlusion in C++ against a massif's full rectangular AABB (whose empty top corners would falsely count flank-visible POIs as occluded, disagreeing with `is_solid()` ray-marches in tests and gameplay).

## 3. Constraints

- **Scope:** `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}`, `addons/dk_voxel/src/terrain/terrain_resources.cpp`, `addons/dk_voxel/src/selftest.cpp`, `tests/test_city.gd`, and `docs/design-docs/flooded_city_tower_gdd.md`.
- **GDScript API (`terrain_resources.cpp`):** Add `CityPOI::RUIN_MASSIF` mapped to `&"ruin_massif"` in `get_pois()` (`tier = 1`). All existing `CityTerrainGenerator` methods and keys stay backwards-compatible.
- **Clearances:**
  - Starter foundation clear zone `[-18, +18]` XZ (`FOUNDATION_CLEAR = 35 m`) stays completely empty.
  - Sea-level POIs (including `RUIN_MASSIF`) maintain `>= 28 m` 2D water gap (`SEA_GAP = 32.5 m` pre-scatter) between distinct POIs.
  - Floating Islands maintain `>= 20 m` 3D clearance (`FLOAT_GAP = 25.0 m` pre-scatter) from all other POIs (including `RUIN_MASSIF`).
- **Spawn contracts:** Preserve all existing spawn counts and outdoor floor/headroom/cross-kind-separation rules (`player` 4, `core` 1, `backpack` 1 on Beacon Spire, `crate >= 28`, `crate_low >= 6`, `crate_mid >= 8`, `crate_high >= 6`, `drum >= 6`, `tank >= 6`, `slab >= 6`).
- **Far LOD:** `VoxelWorld` uses `far_levels = 3` (`~1024 m` horizon), easily covering the `~280 m` playable basin and `340 m+` skyline. `RUIN_MASSIF` must render its stepped triangular building silhouette cleanly at `cell = 2.0` and `4.0`.

## 4. Approaches Considered

| Approach | Pros | Cons |
|---|---|---|
| **1. Dedicated Building-Triangle Massifs (`RUIN_MASSIF`) + Pocket Layout (Picked, user)** | Matches the reference image's stepped multi-tower mountain silhouette directly; keeps `RUIN_CLUSTER` and all 5 POI types intact; clean clearance rules; fast per-block culling and far LOD; enforces BotW hide-and-reveal by construction | Adds one new `CityPOI::Kind` (`ruin_massif`) |
| 2. Chained `RUIN_CLUSTER` Ridges (No New POI Kind) | Zero API/enum changes; reuses `add_ruin_cluster()` | Gluing 3 independent rectangular reefs tends to read as 3 separate boxes rather than one cohesive stepped mountain; requires special-casing water-gap clearance rules between touching clusters |
| 3. Procedural Flooded-Ridge Field (Continuous Mountain Ranges) | Deepest natural fjord-like occlusion | Major rewrite of `city_terrain.cpp`; risks turning Wind Waker sailing channels into a cramped maze and complicates far-LOD culling and clearance guarantees |

**Decision:** Approach 1 **(user)**.

## 5. Detailed Design

### 5.1 `RUIN_MASSIF` Geometry (`add_ruin_massif`) & Scatter

Each `RUIN_MASSIF` is a wide, multi-building urban mountain ridge oriented roughly broadside to the starter foundation (`tangent_yaw = true`, `±0.25 rad` jitter):

```text
  Elevation along local X (60-86 m wide, 48-68 m peak):
                  /\  /\
                 /  \/  \      <- 1-2 tall central leaning towers (88-100% roof_y)
             /\/\  ||||  /\/\  <- 2 mid-shoulder leaning towers (58-78% roof_y)
          __/ |  \ |||| /  | \__ <- 2-3 outer flank towers (34-54% roof_y)
  ~~~~~~~/__stepped rubble skirt__\~~~~~~~  water (y = 0)
```

- **Macro dimensions (my call):**
  - `size.x` (ridge width): `60–86 m` (subtends `~34°–52°` of horizontal view from the foundation at `r = 80–125 m`).
  - `size.z` (ridge depth): `26–36 m`.
  - `base_y = BED` (`-14 m`), `roof_y = 48–68 m` (peak height).
- **Deterministic tower list helper (`massif_towers(poi)`):**
  - A pure helper function computes the 5–7 local-space tower descriptors `(x0, z0, x1, z1, roof, id, max_tilt, lean_inward)` from `poi.size`, `poi.roof_y`, and `poi.id`, shared by **both** `add_ruin_massif()` (SDF evaluation) and `sightlines()` (accurate triangular occlusion checks) **(my call)**.
  - **Tower layout along local X:**
    - **Central peak (2 towers or 1 wide + 1 leaning partner near `x = 0`):** `w, d = 12–16 m`, height `88–100%` of `roof_y`, leaning inward toward each other (`10°–18°`) so their upper silhouettes meet/overlap into a bold jagged apex.
    - **Mid-shoulder towers (2 towers at `x ≈ ±0.34 * hx`):** `w, d = 10–14 m`, staggered in Z (`±3–6 m` for 3D depth), height `58–78%` of `roof_y`, leaning inward (`14°–22°`) toward the peak.
    - **Outer flank towers (2–3 towers at `x ≈ ±0.66..0.82 * hx`, plus optional front/back buttress stub):** `w, d = 9–13 m`, staggered in Z, height `34–54%` of `roof_y`, leaning inward (`16°–26°`).
  - All towers use `add_solid_building()` so they inherit the 2.0 m deep 3D waffle-grid window pockets, broken rooflines, physical draping `CITY_OVERGROWTH` / `CITY_FOLIAGE` curtains, and fast far-LOD silhouette path.
- **Shared stepped rubble/cliff skirt:**
  - Broad elliptical/box rocky base rising from `BED` to `y = 6–9 m` under the central peak and stepping down to `y = 1.5–3.5 m` toward the flanks (`CITY_CLIFF_ROCK`, `CITY_MOSS_STONE`, `CITY_BROKEN_CONCRETE`, `CITY_RUBBLE`), with craggy noise displacement so the entire massif feels anchored as one ruined mountain island.
- **Bounds (`compute_poi_bounds`):** Pad `RUIN_MASSIF` horizontally by `4.5 m` and vertically by `3.0 m` so tilted towers and rubble skirts are never sliced flat by the POI AABB.
- **Dense PEAK scatter (`scatter_poi_props`):**
  - **85–125 overlapping props** per massif: dense waterline rubble-cliff clusters along both broadside faces and flanks, rooftop `CITY_FOLIAGE` / `CITY_OVERGROWTH` tree/bush canopies on each stepped tower roof, leaning concrete slabs & rusted steel girders wedged in the valleys between towers, and occasional facade corner carves.
  - All props clamped inside the massif's allowed scatter envelope so `>= 28 m` sea gaps stay intact.
- **Spawn points on `RUIN_MASSIF` (my call):** Place 1 `slab` and 1 `crate_low` on lower/mid walkable ledges per massif (optional reward for climbing the ridges themselves, while keeping all 5 macro POI tiers as the primary loot ladder).

### 5.2 Expanded Archipelago & Pocket-Based Layout (`CityTerrain::lay_out`)

Expand the playable basin to `~280 m` radius (`SKY_FROM = 340.0f`, `SKY_PITCH = 56.0f`) and place POIs in an order designed to create **occluded pockets** behind the building-triangle massifs:

```text
                       [Beacon Spire] (r=225-265, h=135-155, peeking over)
                             ^
                 [Wall]    /   \    [Ship] (hidden behind massif)
                 ======   /     \   _____
                         /       \
              (hidden) [Massif]  [Massif] (r=78-132, tangent ridges)
                          \       /
           [Early Island]  (Start)  ~~~> clear water channel
            (r=56-88,       (0,0)
             visible)      [Massif]
                          /        \
                   [Island]        [Floating Island] (r=135-245, y=48-72)
                   (hidden)        (mostly hidden from start)
```

Placement order in `lay_out()` (retrying up to `ATTEMPTS = 256` seeds/attempts):
1. **Beacon Spire (1):** Outer ring `r = 225–265 m`, `size = 16–18 m`, `height = 135–155 m` (tall enough to crown cleanly above `48–68 m` foreground massifs from `(0, 0)` and across the map).
2. **Building-Triangle Massifs (`RUIN_MASSIF`, 3–4):** Inner-mid occluding ring `r = 78–132 m`, `size.x = 60–86 m`, `size.z = 26–36 m`, `roof_y = 48–68 m`, `tangent_yaw = true`. Placed around distinct compass arcs leaving at least one open foreground corridor (`~60°–90°` wide) for the starter Island and clear water channels between ridges.
3. **Islands (3–4):**
   - **1 foreground Island** placed in the open corridor at `r = 56–88 m` (immediate visible Day 1 destination).
   - **2–3 outer Islands** placed at `r = 150–225 m`, biased into the angular shadows behind the `RUIN_MASSIF` ridges.
4. **Huge Static Voxel Ships (2–3):** Placed at `r = 150–230 m`, biased into the angular shadows behind the `RUIN_MASSIF` ridges (hidden from `(0, 0)`).
5. **Standalone `RUIN_CLUSTER`s (2–3):** Kept intact as medium-scale 3-tower leaning triangles (`20–28 m` wide, `38–56 m` tall) placed at `r = 95–215 m` in channels and outer pockets.
6. **Huge Walls (2):** Outer ring `r = 215–265 m`, `size = 64–86 × 10–14 m`, `height = 62–78 m`, `tangent_yaw = true`, placed in arcs behind the massifs so they reveal dramatically once you clear the inner ridges.
7. **Floating Islands (3–4):** Sky layer `r = 140–245 m`, `base_y = 48–72 m`, `height = 14–18 m`, biased behind the `RUIN_MASSIF` ridges so most stay hidden from sea level at `(0, 0)` and emerge as you sail out or climb.

### 5.3 Strict BotW Sightlines & Occlusion Verification (`CityTerrain::sightlines`)

Replace the old "see every tier from foundation" check with a **strict hide-and-reveal check** that uses accurate triangular occlusion for `RUIN_MASSIF`:

- **Accurate massif occlusion (`crosses_poi`):** For standard POIs, ray-vs-AABB uses `poi.bmin..bmax`. For `RUIN_MASSIF`, ray-vs-POI checks against the world-space AABBs of the massif's individual stepped towers from `massif_towers(poi)` (plus its base rubble plinth) instead of its full rectangular bounding box — so C++ `sightlines()` matches actual solid geometry and agrees with `tests/test_city.gd`'s `is_solid()` ray-march **(my call)**.
- **Sightline rules enforced by `lay_out()`:**
  1. **Foundation (`eye = (0, 3.7, 0)`):**
     - Sees the **Beacon Spire** (macro north-star landmark).
     - Sees **at least 1 Island** (immediate early-game pull).
     - Sees **at most 5 non-massif POIs total** (counting `ISLAND`, `SHIP`, `WALL`, `FLOATING_ISLAND`, `RUIN_CLUSTER`, `SPIRE`) — preventing visual overwhelm.
     - **At least 50% of all non-massif POIs are occluded** from `(0, 3.7, 0)` (including at least 1 occluded Ship and at least 1 occluded Island).
  2. **Reveal & macro navigation (my call):**
     - From the top of every **Island** and **Ship**, the **Beacon Spire** is visible.
     - **Per-massif reveal:** From the peak of **each `RUIN_MASSIF`**, at least **1** POI that was occluded from `(0, 3.7, 0)` becomes visible (so climbing any building-triangle always pays off with a discovery).
     - **Aggregate reveal:** Across all `RUIN_MASSIF` peaks and foreground Island(s) combined, at least **2 distinct** previously-occluded POIs become visible.

## 6. Verification & Tests

- **C++ selftest (`addons/dk_voxel/src/selftest.cpp`):** Build via `addons/dk_voxel/build.sh` and verify `generate_block()` matches `voxel()` bit-for-bit across blocks intersecting `RUIN_MASSIF` (both near-field `0.5 m` and far-LOD `2.0 m`).
- **City test suite (`tests/run.sh city`):**
  - Verify `ruin_massif` count (`3–4`), alongside all existing POI counts (`island` 3–4, `ship` 2–3, `wall` 2, `floating_island` 3–4, `spire` 1, `ruin_cluster` 2–3) across all 8 seeds.
  - Verify `ruin_massif` geometry: solid central peak, stepped triangular profile (air at outer upper corners where flanking towers are shorter), solid in far LOD (`cell = 2.0, 4.0`), and `>= 40` PEAK scattered props.
  - Update `_check_sightlines()` to verify strict BotW hide-and-reveal: foundation sees Beacon Spire + `>= 1` Island, sees `<= 5` non-massif POIs total, `>= 50%` of non-massif POIs are occluded from the foundation (including `>= 1` Ship and `>= 1` Island), each `RUIN_MASSIF` peak reveals `>= 1` previously occluded POI (`>= 2` distinct in aggregate across massif peaks + foreground islands), and Islands/Ships see the Beacon Spire.
  - Verify all clearances (`>= 28 m` 2D, `>= 20 m` 3D), spawn counts/clearances/separation, and determinism across all 8 seeds.
- **Performance check:** Run `benchmarks/bench_city.gd` to confirm p99 stays `<= 16.7 ms` at 1080p.
- **GDD sync:** Update Section 5 of `docs/design-docs/flooded_city_tower_gdd.md` to reflect `RUIN_MASSIF` building-triangles, the ~280 m archipelago basin, and strict BotW hide-and-reveal sightlines.

## 7. Left to the Builder

- Exact tower count (5–7), per-tower width/depth/offset jitter, and tilt angle distribution inside `massif_towers()`.
- Exact rubble skirt noise frequency, terrace heights, and PEAK scatter anchor counts within the 85–125 prop target.
- Exact angular-shadow bias heuristics in `lay_out()` to achieve a high first-few-attempts pass rate across seeds.
- Exact camera waypoints in `benchmarks/bench_city.gd` if updated for the wider ~280 m basin.
