# Flooded Archipelago & 5-POI City — Design

Source: [flooded_city_tower_gdd.md](../../design-docs/flooded_city_tower_gdd.md), [2026-12-01-solo-loop-design.md](2026-12-01-solo-loop-design.md), and the design conversation on 2026-12-02.
**(user)** marks what the creator decided in the conversation. **(my call)** marks what the author filled in; every one is open to correction. This spec supersedes the **World** layout and building interior rules in the solo-loop design, and will also be reflected in the GDD's World & Procedural City Design section.

## 1. Intent and Why

The previous city generator built hollow, cramped rectangular skyscrapers (12–20 m wide, 4 m storeys, 4×4 m enclosed stairwells, and 0.25–0.55 m furniture). On a 0.5 m SDF voxel grid, sub-voxel interiors melted into noisy blobs and repetitive tiny rooms killed the desire to explore.

This redesign flips the city inside out **(user)**:

- **No enterable building interiors.** Ruined buildings become **solid, unenterable, tearable monoliths** that serve as the medium/small "hills" in *Breath of the Wild*'s triangle rule—shaping silhouettes, hiding and revealing distant landmarks, and acting as vertical urban cliffs to climb, bridge, or harvest voxel materials from.
- **Wind Waker archipelago pacing.** Distinct points of interest (POIs) and small ruined-building clusters sit separated by wide open flooded channels (30–60 m of water), so boats, rafts, gliders, and contraptions genuinely matter for traversal and sightlines stay crisp.
- **Five-tier risk/reward POI ladder.** Every run contains five recognizable macro POI types—**Islands**, **Huge Static Voxel Ships**, **Huge Walls**, **Floating Islands**, and a **Beacon Spire**—all present in the playable city from Day 1, layered by distance and altitude so players can immediately spot high-stakes landmarks and decide whether to play it safe or engineer something reckless.
- **PEAK's "throw stuff at the wall randomly" generation.** Rather than authoring guaranteed climbable stairs or verifying "fair" routes, the generator throws bold secondary voxel shapes (tilted slabs, protruding girders, containers, rubble ledges, broken bridge stubs, slick upper-altitude patches) randomly onto and around every POI. Exploring feels like scaling a wild, unpredictable ruined mountain where you improvise with climbing and contraptions.

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
1. **Readable at 0.5 m voxels:** Every structural feature and scattered prop is chunky (≥ 1.0–1.5 m thick in at least two axes) so surfaces mesh cleanly without sub-voxel mush.
2. **All 5 POI archetypes live in every seed:** Islands, Huge Voxel Ships, Huge Walls, Floating Islands, and the Beacon Spire all appear in the playable archipelago on Day 1 **(user)**.
3. **BotW Triangle Rule sightlines:** From the starter foundation, multiple early/mid POIs and the Beacon Spire are immediately visible; from mid/high POIs, other POIs, the Spire, and the foundation remain readable across open water.
4. **PEAK-style organic variety:** Random overlapping exterior props give every tower, ship, wall, island, and spire an uncurated, climbable-by-improvisation silhouette.
5. **Performance headroom:** Removing hollow interiors reduces voxel surface area and SDF complexity; target remains ≤ 16.7 ms p99 at 1080p on M1 (8 GB) with dynamic resolution.

### Non-Goals
- Enterable building interiors, rooms, stairwells, doors, or furniture **(user)**.
- Guaranteed climb-path verification or navmesh/reachability checks on POIs **(user)**.
- Moving/buoyant voxel ships (ships are static world terrain, still tearable for voxels) **(user)**.
- **Material palette (user):** May add new voxel materials in `city_materials.tres` / `CityMaterial` / `Mat` using existing textures in `game/materials/textures/` (within `dk_voxel`'s 32-material cap; 14 slots are currently used) so POIs like brick ruins, grassy overgrown island tops, rusty ship hulls, and rocky floating-island undersides read distinctly.

### Anti-Goals
- Hand-verified "designer stairways" or uniform floor-by-floor ladders up POIs.
- Sub-voxel-scale clutter (< 0.75 m thin legs, railings, or furniture).
- Cramped, uniform 3×2 tower grids that turn the water into narrow alleys.
- IP-copied names or aesthetics: POIs are conceptually inspired by *Wind Waker*, *Skyward Sword*, *BotW*, and *Attack on Titan*, but visually belong to our own flooded post-apocalyptic metropolis (salvaged freighters, reinforced seawalls, broadcast/beacon spires, torn city blocks) **(my call, per solo-loop anti-goal)**.

## 3. Constraints

- **C++ generator in project-local `dk_voxel`:** `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}` and `terrain_resources.{h,cpp}` only; never edit upstream engine repos.
- **Deterministic & thread-safe:** `generate_block(origin, cell, out)` must remain a pure function of `(seed, origin, cell)` with thread-local column caching.
- **Voxel cell size:** `0.5 m` near field; far LODs (`cell > 1.5 m`) must preserve macro silhouettes (Spire, Huge Walls, Floating Islands, Ships, Skyline) without popping.
- **Existing gameplay contracts:**
  - Starter foundation stays at `(0, 0)`, 16×16 m (`[-8, +8]`), top at `y = +2.0 m`, clear water around it.
  - Sea bed at `y = -14.0 m`; Day 1 waterline at `y = 0.0 m`.
  - `VoxelViewer` near view distance is `128 m` horizontal, `96 m` vertical, with `far_levels = 3` covering the full archipelago and horizon skyline.
  - Spawn point queries (`get_spawn_points(kind)`) must still supply `player` (4), `core` (1), `backpack` (1), `crate` (≥ 28), `drum` (≥ 6), `tank` (≥ 6), and `slab` (≥ 6), every point clear of solids with solid ground underneath.

## 4. Approaches Considered

| Approach | Pros | Cons |
|---|---|---|
| **1. Unified POI + Scattered Primitive List in C++ (Picked, user)** | Literally implements PEAK's "throw stuff on top" with arbitrary tilted/overlapping boxes, cylinders, and wedges; fast per-block AABB culling; 100% deterministic, tearable, far-LOD visible, and co-op-ready | Layout tuning needs a quick C++ rebuild; small layout-time memory (~few KB for primitive list) |
| 2. Pure analytic per-POI SDFs in C++ | Zero extra data structures; closest to old `city_terrain.cpp` | Arbitrary tilted/overlapping random props are awkward and expensive in stateless per-voxel hash grids (3×3×3 cell neighborhood lookups per voxel) |
| 3. Analytic C++ macro-shapes + GDScript scatter | Faster GDScript iteration for prop placement | GDScript voxel edits eat RAM, don't appear in far LODs, complicate future co-op sync; static meshes wouldn't be tearable |

**Decision:** Approach 1 **(user)**.

## 5. World Layout — Wind Waker Archipelago

The playable basin is organized in loose radial bands around the starter foundation at `(0, 0)`, separated by **30–60 m open-water channels** **(user: archipelago density; exact band radii my call)**:

```text
  y = 110 m                                           [Beacon Spire]
                                                            ||
  y =  70 m        [Floating Island]                        ||
                        \___/             [Floating Island] ||
  y =  50 m  ===========                     \___/          ||
             [Huge Wall]    [Tall Ruin]                     ||
  y =  20 m  |  |  |  |        |  |     ____/=====\___      ||
  y =   5 m  |  |  |  | [Island]  |   /  Voxel Ship   \     ||
  ~~~~~~~~~~~+~~+~~+~~+~~~~~~~~+~~+~~+~~~~~~~~~~~~~~~~~+~~~~++~~~~ water (y=0)
                   (Starter Foundation at center, y=+2)
```

- **Center (0–35 m):** Starter foundation (`16×16 m`, top `+2 m`) surrounded by open water so launch sightlines radiate cleanly in 360°.
- **Inner Ring (45–85 m) — Islands (3–4 POIs):** Early-game low-stake destinations, evenly distributed around the compass with angular jitter.
- **Mid Ring (75–130 m) — Huge Static Voxel Ships (2–3 POIs) & Standalone Ruined Building Clusters (2–3 small hill-groups):** Mid-stake destinations placed in the open channels and outer flanks between Islands.
- **Outer Ring (130–185 m) — Huge Walls (2 segments) & Beacon Spire (1 macro landmark):**
  - Two colossal wall segments framing opposite/angled arcs of the horizon (not a closed prison ring, so the distant skyline and sea still breathe).
  - One towering Beacon Spire placed in a clear sightline gap so it dominates the skyline from the foundation and from every major POI.
- **Upper Sky Layer (80–160 m radius, y = 45–85 m) — Floating Islands (3–4 POIs):** Suspended above open water and mid-ring channels (never directly blocking the foundation's sightline to the Beacon Spire).
- **Horizon Skyline (radius ≥ 220 m):** Sparse, massive solid ruined monoliths continuing to the horizon as atmospheric framing (no interiors, fast far-LOD boxes).

**Clearance rule (my call):** Every sea-level POI (Island, Ship, Wall, Spire, standalone Ruined Building group) enforces a minimum horizontal water gap of **28 m** between distinct POIs (buildings within the same Island may sit 4–10 m apart). Floating Islands enforce a minimum 3D clearance of **20 m** from all other POIs.

**Sightlines (BotW Triangle Rule, my call):** `CityTerrain::lay_out()` retries up to 64 seeds/attempts until:
1. From the foundation (`y = 3.7 m`), at least 2 Islands, at least 1 Ship, at least 1 Huge Wall, at least 1 Floating Island, and the Beacon Spire are directly visible.
2. From the top of each Island and Ship, both the foundation and the Beacon Spire are visible.

## 6. The Five POI Archetypes + Ruined Buildings

All player-facing structures use bold, chunky geometry (walls/slabs ≥ 1.0–2.0 m) and existing `CityMaterial` IDs.

### 0. Ruined Buildings (Solid BotW "Hills")
- **Role:** Decorative terrain, sightline framers, climbable urban cliffs, tearable material sources **(user)**.
- **Form (my call):** Solid monoliths (`10–22 m` wide, `14–48 m` tall) with stepped setbacks, beveled/broken rooflines (noise-carved upper corners), and exterior-only facade banding (concrete, broken concrete, steel corner ribs, recessed dark char window grooves—zero interior voids).
- **Placement:** Grouped in 1–3s on Islands and standalone reef clusters, or leaning/half-submerged beside Ships.

### 1. Islands (*Wind Waker* — Early, Low Stake / Low Reward)
- **Role:** Safe Day 1 sailing/swimming destinations before the flood swallows them **(user)**.
- **Form (my call):** Broad low terrain plinth (`22–36 m` diameter, `y = -14` sea bed rising to `y = 2–8 m` stepped plaza/rubble terraces) topped with 1–3 short solid ruined building stubs (`y = 10–22 m`), weathered concrete seawall steps, timber docks/piers, and sludge/rubble beaches.
- **Stakes & Rewards:** Low fall risk, gentle water entry, forgiving climb surfaces. Spawns basic `crate` caches, timber/concrete/rubber `slab`s, and occasional `drum`s.

### 2. Huge Static Voxel Ships (Mid Stake / Mid Reward)
- **Role:** Iconic mid-range exploration targets wedged in the flooded streets **(user)**.
- **Form (my call):** Massive static freighter/barge hulls (`36–52 m` long, `12–16 m` beam, `y = -4` keel to `y = 10–14 m` main deck, with an aft bridge superstructure rising to `y = 18–24 m`), oriented at arbitrary yaw and tilted 5°–15° roll/pitch so one side dips near the water and the other juts high in the air. Built from thick `CITY_STEEL` hull plates, `CITY_TIMBER` deck planking, stacked `CITY_STEEL`/`CITY_FOAM`/`CITY_RUBBER` cargo containers, and broken crane/mast booms.
- **Stakes & Rewards:** Further from base, steep tilted steel hulls (slick when wet!), moderate fall heights. Rich in `drum`s (fuel), mid-tier `crate`s, and harvestable steel.

### 3. Huge Walls (*Attack on Titan* — Late, Mid Stake / Mid Reward)
- **Role:** Colossal mid-risk/mid-reward vertical barriers towering over the rising flood **(user)**.
- **Form (my call):** Massive straight or gently angled concrete-and-steel seawall/dam monoliths (`60–90 m` long, `10–14 m` thick, `45–65 m` tall) with deep vertical buttress ribs every 14–16 m, a wide walkable battlement crown (`y = roof`) with crenellated concrete parapets, and 1–2 jagged blown-out breaches (partial notches or mid-wall collapse scars) that break up the silhouette.
- **Stakes & Rewards:** Long sheer vertical climb (or contraption ascent) with high fall consequences if you slip, offset by a wide, stable battlement top. Spawns mid-to-high `crate` caches, `tank`s, and `slab`s along the top walkways and breach ledges.

### 4. Floating Islands (*Skyward Sword* — Late, High Stake / High Reward)
- **Role:** Sky-high destinations that reward daring flight/launch contraptions **(user)**.
- **Form (my call):** Chunky torn-off city blocks (`18–30 m` across, `10–16 m` thick) floating at `y = 45–85 m`. Rough, inverted tapered rocky/rubble undersides (`CITY_RUBBLE` / `CITY_BROKEN_CONCRETE`) with dangling steel girders/rebar underneath, and a flat-to-stepped urban plaza + 1–2 ruined building stubs or broken highway slabs on top.
- **Stakes & Rewards:** Cannot be walked or swum to; falling means severe fall damage or a long drop into open water far from your craft. Spawns high-value `crate` caches, `tank`s, and rare material stacks.

### 5. Beacon Spire ("Sheikah Tower" — Extra High Stake / Extra High Reward)
- **Role:** The unmistakable macro magnet visible from everywhere in the city **(user)**.
- **Form (my call):** One colossal salvaged broadcast/beacon monolith (`14–18 m` base tapering to `8–10 m` shaft, `100–120 m` tall) built from dark reinforced concrete core + exposed steel exoskeleton ribs, ringed by 4–6 irregular cantilevered observation/antenna decks at varied heights and topped with a bold wide crown platform + twin antenna masts (`+18 m` above the crown). Upper shaft sections include patches of slick `CITY_ICE` / `CITY_PERMAFROST` or overhangs so pure hands-only climbing is treacherous without planning or contraptions.
- **Stakes & Rewards:** Highest fall lethality, slick upper hazards, longest trek from the starter foundation. Holds the **Backpack** (`backpack` spawn) on or near the crown plus concentrated high-tier `crate`s and `tank`s.

## 7. PEAK-Style Primitive Scatter System (`CityProp`)

Directly after `CityTerrain::lay_out()` places the macro POIs, a deterministic **scatter pass** runs over each POI and throws `CityProp` primitives onto its surfaces and surroundings **(user: PEAK philosophy; primitive types my call)**.

### Data Model (`city_terrain.h`)
- `CityPOI`: `{ Kind kind; Vec3 center; float yaw; AABB bounds; int tier; uint32_t id; std::vector<CityProp> props; }`
  - `Kind`: `ISLAND`, `SHIP`, `WALL`, `FLOATING_ISLAND`, `SPIRE`, `RUIN_CLUSTER`, `SKYLINE`.
- `CityProp`: `{ Shape shape; Vec3 pos; Vec3 half_extents; Vec3 rot_axis; float rot_angle; uint8_t material; float noise_amp; bool carve; bool far_visible; }`
  - `Shape`: `OBB` (oriented box — slabs, girders, containers, broken bridge decks, parapets), `CYLINDER` (tanks, chimneys, pilings, fallen pipes), `ROCK_BLOB` (noise-displaced ellipsoid — rubble piles, debris outcrops, hanging underside chunks).
  - `carve = true` lets the scatter pass also punch jagged craters, breaches, and broken corners out of solid monoliths using the exact same primitive list.

### What Gets Thrown On Top (Examples, my call)
- **On Ruined Buildings & Islands:** Tilted fallen concrete slabs leaning against walls, protruding horizontal steel I-beams, rubble mounds at bases, broken skybridge stubs jutting over water, rooftop concrete bulkheads and fuel/water drum pads.
- **On Ships:** Askew shipping containers (`6×2.5×2.5 m`), broken steel crane arms, leaning timber/steel ramps, rubble/sludge crust near the waterline.
- **On Huge Walls:** Protruding maintenance catwalk stubs, jagged breach craters (`carve = true`), fallen concrete blocks piled at the foot, steel crane/winch frames on the battlement, occasional slick `CITY_ICE` / `CITY_SLUDGE` streaks.
- **On Floating Islands:** Dangling steel girders below, tilted road slabs jutting off the rim, overturned rubble chunks, small ruined kiosk/tower blocks.
- **On the Beacon Spire:** Irregular cantilevered steel decks, broken radar/dish slabs, protruding antenna struts, and upper-altitude `CITY_ICE` patches.

**Explicit PEAK rule:** The scatter pass uses seeded randomness within loose geometric bands (e.g., "throw 8–16 props around the surface of this POI at random heights and tilt angles"). It **never** validates climbability, spacing between handholds, or whether one seed is easier than another **(user)**.

### Evaluation & Performance
- `near_pois(lo, hi, out)` filters `pois` by 2D (XZ) AABB overlap, cached per column in `generate_block()` just like `near_towers()` today.
- Inside `voxel_at(p, cell, near)`:
  - Skip any `CityPOI` whose 3D AABB (+ `cell` margin) does not contain `p`.
  - Evaluate the POI's macro SDF, then iterate its `props` (skipping props whose AABB does not contain `p`, and skipping `!prop.far_visible` when `cell > 1.5f`).
  - Additive props use `n.add(d, prop.material)`; subtractive (`carve`) props apply `max(sd, -d)` to the POI's local distance before merging into `Nearest`.

## 8. Spawn Points & GDScript API

### `CityTerrainGenerator` API (`terrain_resources.{h,cpp}`)
- Keep `seed`, `is_solid(pos)`, `get_spawn_points(kind)` intact.
- Add **`get_pois() -> Array[Dictionary]`** returning `{ "aabb": AABB, "kind": StringName, "tier": int, "center": Vector3 }` for every non-skyline POI (`&"island"`, `&"ship"`, `&"wall"`, `&"floating_island"`, `&"spire"`, `&"ruin_cluster"`).
- Keep **`get_towers()`** as a compatibility shim (returning the same POI dicts with `&"landmark"` mapped from `SPIRE` and `cluster` mapped to `0..2` for the first 3 Islands/clusters) OR update `tests/test_city.gd` and `benchmarks/bench_city.gd` to use `get_pois()` directly **(my call: update both scripts to `get_pois()` cleanly and remove the dead `cluster`/interior concepts)**.

### Spawn Point Placement (`spawn_points(kind)`)
All spawn points are now **outdoor** (rooftops, island plazas, ship decks, wall battlements, floating island tops, spire platforms, and scattered prop ledges) — tested with `!solid(p) && !solid(p + (0, 0.8, 0)) && solid(p - (0, 1.2, 0))`:
- `player` (4) & `core` (1): Starter foundation (unchanged).
- `backpack` (1): Top crown (or highest clear platform) of the **Beacon Spire** **(my call)**.
- `crate` (≥ 28 total): Distributed across all 5 POI types (Islands ~8, Ships ~6, Walls ~6, Floating Islands ~5, Beacon Spire ~5).
- `drum` (≥ 6): Concentrated on Ships, Islands, and Wall battlements.
- `tank` (≥ 6): Concentrated on Huge Walls, Floating Islands, and the Beacon Spire.
- `slab` (≥ 6): Distributed across Islands, Ruin Clusters, and Floating Islands.
- *(Future game-side loot table hook, my call)*: Optionally expose `get_spawn_points(&"crate_low")`, `&"crate_mid"`, `&"crate_high"` (with `&"crate"` returning the union of all three) so the game can weight starter devices vs. rockets/hover plates/cannons by POI risk tier without breaking existing callers.

## 9. Tests, Benchmarks & GDD Sync

- **`tests/test_city.gd`:**
  - Verify determinism across the same 8 seeds (`a == b`, `seed 5 != seed 6`).
  - Verify every seed generates all 5 POI types in expected counts (`island` 3–4, `ship` 2–3, `wall` 2, `floating_island` 3–4, `spire` 1).
  - Verify open-water archipelago clearances between sea-level POIs and 3D clearances for Floating Islands.
  - Verify BotW sightlines from the foundation and from Islands/Ships to the Beacon Spire and foundation.
  - Verify all spawn point counts and floor/headroom clearance.
  - Remove obsolete `_entries()` (waterline interior doors) and `_wear()` (hollow shell wall sampling) tests; replace with a check that POIs have solid terrain and outdoor walkable tops.
- **`benchmarks/bench_city.gd`:**
  - Replace cluster/walk-inside camera tracks with an archipelago tour: foundation panorama toward the Beacon Spire, Island & Ship flybys, Huge Wall & Floating Island orbit, and wide archipelago flight.
  - Re-verify p99 ≤ 16.7 ms at 1080p.
- **`docs/design-docs/flooded_city_tower_gdd.md`:**
  - Update **Section 5 (World & Procedural City Design)** to reflect unenterable ruined buildings as BotW hills, Wind Waker archipelago spacing, the 5 POI archetypes with their risk/reward tiers, and PEAK-style random scatter.

## 10. Left to the Builder

- Exact prop counts, tilt ranges, and noise frequencies per POI type.
- Exact facade banding patterns and roof-step details on solid ruined buildings.
- Exact ship hull profile curves, container colors/materials, and wall buttress spacing.
- Exact skyline spacing and height distribution beyond 220 m.
- Exact camera paths in `benchmarks/bench_city.gd`.
