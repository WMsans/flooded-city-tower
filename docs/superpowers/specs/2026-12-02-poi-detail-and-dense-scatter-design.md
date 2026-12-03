# Detailed 3D POI Architecture & Dense PEAK Scatter — Design

Source: [2026-12-02-archipelago-poi-city-design.md](2026-12-02-archipelago-poi-city-design.md), reference images (tilted overgrown voxel ruins + *PEAK* mountain cliff packing), and the design conversation on 2026-12-02.
**(user)** marks what the creator decided. **(my call)** marks what the author filled in; every one is open to correction.

## 1. Intent and Why

The archipelago layout and five POI tiers are in place, but up close the geometry still reads too bare and primitive **(user)**:

- **Ruined buildings** are vertical boxes with flat 2D-painted `CITY_CHAR` window stripes — no tilt, no recessed 3D window depth, no protruding floor ledges/columns, and no draping overgrowth or rubble skirts.
- **The other four POI types** (Islands, Ships, Huge Walls, Floating Islands, Beacon Spire) suffer from the same smoothness — single-pass cones, slabs, and boxes without layered architectural relief.
- **Thrown-on `CityProp` pieces** are far too sparse (8–16 per POI) compared to *PEAK*, where cliffs and surfaces are densely packed with overlapping thrown-on blobs and slabs.

This upgrade brings **real 3D architectural relief** to every POI while scaling the thrown-on voxel scatter to **PEAK-level density**, using a balanced composition **(user)**: architectural detail stays crisp and readable on building facades, ships, walls, and the spire, while dense overlapping PEAK blobs pack the cliffs, rubble skirts, floating-island undersides, breach scars, and localized climb-crusts.

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
1. **Tilted, deeply carved ruined buildings:** Deterministic leaning/tilted towers (intentionally allowed to overlap/intersect each other and surrounding terrain to form varied triangular silhouettes and negative-space "triangles" in voxel space) with genuine **~2.0 m deep** 3D waffle-grid facades (protruding floor slabs + vertical mullions + deep recessed window pockets), jagged broken rooflines, cascading `CITY_OVERGROWTH` / `CITY_FOLIAGE` curtains, rooftop voxel foliage canopies, and shattered base rubble skirts **(user)**.
2. **Matching architectural relief on all 5 POI archetypes:** Stratified seawalls & broken piers on Islands; hull strakes, cargo holds, multi-tier bridge & smokestack on Ships; recessed buttress arches, walkways & gatehouse bastions on Huge Walls; stratified rock ledges, broken highway overhang & satellite rock chunks on Floating Islands; recessed truss bays, mechanical collars & dish/antenna modules on the Beacon Spire.
3. **PEAK-density thrown-on pieces:** 60–140 overlapping thrown-on `CityProp` blobs/slabs/girders/foliage pieces per POI, arranged in dense overlapping clusters rather than sparse isolated shapes.
4. **Expanded stylized material palette:** Replace `Brick` texture with `/home/jeremy/Pictures/slops/Materials_Stylized/4k JPEG/Stylized_01_Bricks`, fix `Timber`'s removed `bricks_wall_02` reference, and add 5 new materials from existing `game/materials/textures/` (`MOSS_STONE`, `CLIFF_ROCK`, `FOLIAGE`, `SNOW`, `WEATHERED_STONE`; 24 total, within the 32-material cap) **(user)**.
5. **Fast chunk generation & far LOD:** Per-block prop culling in `generate_block()` keeps generation fast despite 6–10× more props per POI; far LOD (`cell > 1.5 m`) skips fine facade recesses and small props so the 16.7 ms p99 budget holds.
6. **All archipelago contracts preserved:** Deterministic per seed, 100% solid unenterable cores, ≥ 28 m sea-level water gaps, ≥ 20 m 3D floating-island clearance, BotW sightlines, and all outdoor spawn point counts/clearances intact.

### Non-Goals
- Enterable building interiors, hollow rooms, or climb-path verification (remains explicitly out of scope per the archipelago spec).
- Changing the archipelago macro layout rings, POI counts, or `CityTerrainGenerator` GDScript API.

### Anti-Goals
- Burying every architectural facade under wall-to-wall blobs so window grids, ship decks, and wall arches disappear **(user)**.
- Sub-voxel detail (< 0.75 m thin struts or 0.25 m window mullions) that melts into mush on the 0.5 m voxel grid.
- Linear per-voxel iteration over 100+ props in `voxel_at()` without block-level culling.

## 3. Constraints

- **Scope:** `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}`, `addons/dk_voxel/src/selftest.cpp`, `game/materials/material_ids.gd`, `game/materials/city_materials.tres`, `game/materials/textures/stylized_bricks/`, `tests/test_materials.gd`, and `tests/test_city.gd`.
- **Voxel resolution:** 0.5 m near field (`cell <= 1.5f` for full 3D architectural relief; `cell > 1.5f` uses clean macro silhouettes + `far_visible` props only).
- **Thread-safety & determinism:** `generate_block()` remains a pure function of `(seed, origin, cell)` using `thread_local` scratch buffers.
- **Clearance & bounds discipline:**
  - Starter foundation clear zone `[-18, +18]` XZ stays completely empty.
  - Tilted buildings and dense prop clusters may freely overlap/blend with each other inside a POI to create varied triangular silhouettes **(user)**; `compute_poi_bounds()` still pads `bmin`/`bmax` so the POI's own AABB cull does not slice geometry flat, and post-scatter gaps between distinct POIs remain `>= 28 m` (sea-level 2D) and `>= 20 m` (floating-island 3D), matching `tests/test_city.gd`.

## 4. Approaches Considered

| Approach | Pros | Cons |
|---|---|---|
| **1. Upgraded Analytic 3D SDFs + Block-Culled Dense `CityProp` Clusters (Picked, user)** | Periodic 3D window grids, buttress arches, hull ribs, and spire trusses are razor-sharp and cheap analytically; dense PEAK blobs fit naturally in `CityProp` with per-block culling; 100% deterministic, tearable, far-LOD visible, zero extra RAM | Requires a quick C++ rebuild to tune proportions |
| 2. Pre-baked 3D Voxel Stamp Library + Scatter | Easier to author irregular bespoke pieces | Adds a new stamp/rotation/LOD pipeline, increases RAM, and blurs 0.5 m edges under arbitrary tilts |
| 3. Pure `CityProp` Assembly + Per-POI BVH | Single unified primitive representation | Heavy per-voxel cost for 300–600 OBBs per POI vs. periodic analytic SDFs for repeating architecture |

**Decision:** Approach 1 **(user)**.

## 5. Detailed Design

### 5.1 Ruined Buildings (`add_solid_building`)
Used by `RUIN_CLUSTER`, `ISLAND`, `FLOATING_ISLAND`, and `SKYLINE` (skyline skips fine 3D waffle relief when `cell > 1.5f`):

- **Deterministic Lean / Tilt & Voxel Triangles (user + my call):**
  - Towers in `RUIN_CLUSTER` and island towers receive bold deterministic tilts (`10°–26°` around a base pivot near waterline / plaza) and are allowed to lean into and intersect neighboring towers/plinths freely so the SDF union naturally creates dramatic triangular silhouettes and varied negative-space "triangles". Main skyline and floating-island stubs use `0°–16°` tilt.
  - `compute_poi_bounds()` pads `bmin`/`bmax` so the AABB cull never artificially slices a tilted roofline flat.
- **3D Waffle-Grid Facade Relief (`cell <= 1.5f`, user):**
  - Replace the flat painted `CITY_CHAR` stripe with deep **~2.0 m** 3D SDF geometry:
    - **Solid inner core** inset `~2.0 m` from the outer facade shell (clamped safely on narrower stubs so the core stays ≥ 3 m thick), textured with `CITY_CHAR` (dark ruined window interior backing — zero hollow voids).
    - **Outer structural grid** at full facade extents: horizontal floor/spandrel slabs (`~1.2 m` tall every `4.2–4.5 m` in local Y) + vertical structural columns/pilasters (`~1.1 m` wide every `3.8–4.2 m` along local X and Z) + heavier `1.5 m` corner piers.
    - Evaluating `min(inner_core, max(outer_box, -window_cavities))` carves bold `~2.0 m` deep rectangular window bays into all four faces — casting strong shadows and forming generous climbable ledges at 0.5 m voxels.
  - **Broken facade sections:** Low-frequency 3D noise shears off irregular upper corners and notches chunks out of the roofline and outer grid, exposing `CITY_BROKEN_CONCRETE` and `CITY_RUSTED_STEEL` ribs.
- **Cascading Overgrowth:**
  - High-altitude ledges, rooftops, and vertical noise-driven drip curtains running down from the roofline use `CITY_OVERGROWTH` (with slight positive SDF bulge `~0.35 m` on upper ledges so moss/vines read as physical 3D draping clumps).
  - Rooftop voxel tree/bush canopies are added via clustered `CITY_OVERGROWTH` + `CITY_TIMBER` props in `scatter_poi_props()`.

### 5.2 The Five Macro POI Archetypes

1. **Islands (`add_island`):**
   - **Stratified terraced plinth:** Replace the smooth tapered cone with 2–3 stepped rocky/concrete seawall terraces (`y = 1.5`, `plaza_y - 2.5`, `plaza_y`) with craggy angular noise and sandy/rubble shore ledges.
   - **Broken pier & seawall quay:** Timber dock with chunky pilings (`CITY_TIMBER`) and weathered concrete seawall blocks (`CITY_CONCRETE` / `CITY_BROKEN_CONCRETE`) framing the landing.
   - **Detailed ruined buildings:** 1–3 solid waffle-grid buildings (at least one noticeably tilted) rising from the plaza, plus a dense base rubble skirt and rooftop/plaza foliage clusters from scatter.

2. **Huge Static Voxel Ships (`add_ship`):**
   - **Profiled hull:** Tapered bow with raised forecastle deck, horizontal hull strake/rib ridges along the beam (`cell <= 1.5f`), waterline `CITY_RUSTED_STEEL` / `CITY_SLUDGE` crust, and thicker stepped gunwales.
   - **Recessed cargo holds:** 2 shallow `2.0 m` recessed deck wells with raised steel coaming rims along midship (keeping the ship hull solid underneath).
   - **Multi-tier aft bridge:** Stepped 2-tier superstructure with recessed 3D bridge window band (`CITY_CHAR` backed), overhanging bridge wings, chunky cylindrical smokestack (`CITY_RUSTED_STEEL`), and upper radar mast.
   - **Foremast & crane frame:** Stepped mast with horizontal cross-yard and angled boom arm; dense askew shipping container stacks & debris on deck via scatter.

3. **Huge Walls (`add_wall`):**
   - **Buttress arches & recessed bays:** Between the vertical buttress ribs (every `14–15 m`), carve `1.8 m` deep recessed vertical wall bays topped by stepped/arched lintels (`cell <= 1.5f`), plus a protruding mid-height concrete/steel maintenance walkway ledge running along the face.
   - **Gatehouse / watchtower bastions:** 2 protruding fortified bastion towers rising `6–8 m` above `crown_y` with recessed embrasures and crenellated parapets, breaking up the long straight roofline.
   - **Multi-scale breaches & overgrowth:** Keep the jagged upper breach(es) with exposed `CITY_BROKEN_CONCRETE` and protruding `CITY_RUSTED_STEEL` ribs; drape `CITY_OVERGROWTH` down from the battlements and pack the waterline foot with dense PEAK rubble-cliff clusters.

4. **Floating Islands (`add_floating_island`):**
   - **Stratified craggy underside:** Replace the smooth inverted cone with stepped horizontal rock strata + angular vertical cliff noise (`CITY_ROCK` / `CITY_RUBBLE`), so the underside reads as a torn-out geological chunk.
   - **Broken highway / plaza rim:** Protruding broken concrete deck slabs with raised curb/barrier lips jutting past the rocky core on 1–2 sides, topped with a detailed waffle-grid ruined building stub and `CITY_OVERGROWTH` rim.
   - **Underside debris & satellite chunks:** Dense hanging `ROCK_BLOB` underside clusters, dangling `CITY_RUSTED_STEEL` girders/pipes, and 3–5 small orbiting satellite rock chunks (`CityProp`) tucked within the POI's padded AABB.

5. **Beacon Spire (`add_spire`):**
   - **Octagonal/chamfered core + recessed truss bays:** Chamfer the shaft corners and carve recessed vertical structural bays (`1.2 m` deep) between the 4 heavy steel exoskeleton ribs and horizontal structural collar rings every `14 m`.
   - **Layered cantilevered decks:** Upgrade the 5 observation/antenna decks with parapet rim lips, underside support brackets, and mechanical/radar housing pods.
   - **Crown & twin braced masts:** Wider stepped crown platform with perimeter crenellations/railings, twin steel masts linked by 2–3 horizontal/diagonal crossbars, and jagged upper-altitude `CITY_ICE` / `CITY_PERMAFROST` crusts.

### 5.3 Dense PEAK-Style Thrown-On Scatter (`scatter_poi_props`)

- **Target density (my call):** Scale from 8–16 props per POI to **60–140 overlapping pieces per POI**:
  - `ISLAND`: 70–95 props (coastal cliff rock-blob clusters, building base rubble skirts, tilted slabs/girders, rooftop & plaza voxel tree/bush canopies, corner carves).
  - `RUIN_CLUSTER`: 60–85 props (waterline shattered-concrete rubble skirts, leaning broken slabs, protruding steel beams, rooftop overgrowth/tree blobs, facade/corner carves).
  - `SHIP`: 55–75 props (stacked & askew shipping container clusters, broken crane/timber debris, waterline rock/sludge crust blobs, hull breach carves).
  - `WALL`: 100–140 props (dense waterline rubble-cliff clusters along both faces, localized vertical climb-crust rock/concrete blob chains along buttresses, protruding catwalk/pipe stubs, upper ice/sludge patches, breach scar carves — leaving recessed arch bays & battlements readable).
  - `FLOATING_ISLAND`: 65–90 props (dense overlapping rock/rubble blobs packing the tapered underside, dangling steel girders/pipes, broken rim road slabs, rooftop foliage blobs, 3–5 nearby satellite floating rock chunks).
  - `SPIRE`: 80–110 props (dense base rubble skirt, clustered mechanical drums/radar pods & steel struts around collars, localized rock/concrete/ice climb-blobs clinging to the shaft & upper ice zone).
- **Clustered "blob-on-blob" generator (my call):**
  - Instead of placing every prop independently at uniform random positions, generate **cluster anchors** on target zones (cliff bands, rubble skirts, underside rings, climb-crust patches, rooftops) and throw **3–6 overlapping pieces** tightly around each anchor with varied scales (`1.0–3.2 m` half-extents), arbitrary tilts, and `ROCK_BLOB` / `OBB` / `CYLINDER` shapes.
  - This directly produces *PEAK*'s gnarled, bulbous, stepped rock-and-debris silhouettes while keeping every piece chunky (`>= 0.75 m` half-extent) for clean 0.5 m meshing.
- **Bounds & clearance safety:**
  - Keep `try_add()`'s foundation exclusion (`[-18, +18]` XZ) and clamp additive prop centers/extents within each POI's allowed scatter envelope (`poi.bmin - 1.8 .. poi.bmax + 1.8` before expanding `poi.bmin`/`poi.bmax` slightly) so post-scatter `bmin`/`bmax` never violate the `28 m` 2D or `20 m` 3D archipelago clearances.
  - Only mark large silhouette-defining props (`max_ext >= 3.2f`) as `far_visible = true` to keep far-LOD evaluation lean.

### 5.4 Per-Block Prop Culling (`generate_block` & `voxel_at`)

With 60–140 props per POI, looping over all `poi.props` inside `voxel_at()` (512 times per 8×8×8 block) would waste ~50,000+ prop AABB checks per block.

- **Block pre-filter (my call):**
  - In `generate_block(origin, cell, out)`, compute the 3D block AABB `[bx0, by0, bz0]..[bx1, by1, bz1]` (with `cell * 2.0f` margin).
  - Filter `near` POIs into a `thread_local` list of `ActivePOI { const CityPOI *poi; std::vector<const CityProp *> carves; std::vector<const CityProp *> adds; }` containing only POIs whose 3D AABB overlaps the block and only props whose 3D AABB (`bmin - margin .. bmax + margin`) overlaps the block (and `pr.far_visible` if `cell > 1.5f`).
  - Inside the 512-voxel loop, `add_poi()` iterates only `active.carves` and `active.adds` — typically **0–6 props per block** instead of 100+.
  - Single-voxel queries (`voxel()`, `solid()`, `spawn_points()`) use the same `add_poi()` logic via a lightweight direct path (or point-culled `ActivePOI`), keeping exact bit-for-bit consistency between `generate_block()` and `voxel()`.

### 5.5 Materials & Textures (user + my call)
- **Replace Brick texture (`CITY_BRICK`, id 14):** Convert `/home/jeremy/Pictures/slops/Materials_Stylized/4k JPEG/Stylized_01_Bricks/Stylized_01_Bricks_{basecolor,normalOgl,roughness,ambientocclusion,height}.jpg` to `1024×1024` RGBA8 PNG32 in `game/materials/textures/stylized_bricks/` and wire `Brick` in `city_materials.tres` to them.
- **Fix Timber (`CITY_TIMBER`, id 2):** Repoint from the removed `bricks_wall_02` to existing `ground_02` (with warm wood `color_a`/`color_b` tint) so all 4 maps load cleanly.
- **Add 5 new stylized materials** (total 24, within `dk_voxel`'s 32-material cap) in `CityMaterial` (`city_terrain.h`), `Mat` (`material_ids.gd`), and `city_materials.tres` using existing textures in `game/materials/textures/`:
  - `19`: `CITY_MOSS_STONE` / `Mat.MOSS_STONE` (`grass_stones`, density 2200, hardness 3) — mossy seawalls, ruin footings, wet wall bases.
  - `20`: `CITY_CLIFF_ROCK` / `Mat.CLIFF_ROCK` (`cliff_01`, density 2600, hardness 4) — PEAK cliff-blob clusters, island cliffs, floating-island rock strata.
  - `21`: `CITY_FOLIAGE` / `Mat.FOLIAGE` (`ground_foliage_01`, density 700, hardness 1, flammable -> `CHAR`) — lush rooftop tree/bush canopies and thick vine drapes.
  - `22`: `CITY_SNOW` / `Mat.SNOW` (`snow`, density 500, hardness 1, melts at 5 °C -> `WATER`) — high-altitude Beacon Spire snowdrifts & upper crown ledges.
  - `23`: `CITY_WEATHERED_STONE` / `Mat.WEATHERED_STONE` (`stones_01`, density 2400, hardness 3) — island plazas, wall gatehouse bastions, stepped stone towers.

## 6. Verification & Tests

- **C++ selftest (`addons/dk_voxel/src/selftest.cpp`):** Build and run `addons/dk_voxel/build.sh` + selftest to verify `generate_block()` matches `voxel()` bit-for-bit across blocks with dense props and tilted buildings.
- **City test suite (`tests/run.sh city`):**
  - Keep all existing checks passing across all 8 seeds (POI counts, ≥ 28 m / ≥ 20 m clearances, BotW sightlines, solid cores, floating-island unclipped rims, far-LOD visibility, spawn counts/clearances, determinism).
  - Raise `_check_scatter()` minimum from `>= 6` to `>= 40` props per POI so PEAK density is regression-tested.
- **Performance check:** Verify block generation stays snappy and benchmark p99 remains within the 16.7 ms target.

## 7. Left to the Builder

- Exact tilt angle distributions per building role and exact waffle-grid window bay spacing/depths within `3.5–4.5 m` period and `1.0–1.5 m` recess depth.
- Exact cluster anchor counts, blob sizes, and material mix probabilities within the 60–140 props/POI ranges.
- Exact dimensions of ship cargo holds, smokestack, wall gatehouse bastions, and spire collar rings.
- Exact `ActivePOI` struct layout and `thread_local` pool reuse in `city_terrain.cpp`.
