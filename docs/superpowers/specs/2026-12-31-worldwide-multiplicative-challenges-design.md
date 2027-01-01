# Worldwide Multiplicative Challenges, Hazard Toys & PEAK Climbing

Date: 2026-12-31. Project: **Flooded City Tower** (Godot 4.8, Forward Plus, Jolt Physics, `dk_voxel` C++ GDExtension).

---

## 1. Intent & Why

After implementing `2026-12-30-multiplicative-poi-challenges-design.md`, challenges in *Flooded City Tower* are still **too easy** to spark genuine multiplicative gameplay:
- Existing voxel obstacles (`LOOKOUT_TOWER` at `5.8 m`, `HOLLOW_SHELL` at `4.4 m` with two open `1.5 × 1.6 m` roof skylights, `ICE_MONOLITH` at `2.8 m`) let the `0.70 m`-wide player drop straight inside or dry-climb straight over them.
- `ClimbController` gives `~20 m` of uninterrupted dry vertical climb with `0.0/s` idle hang drain, swallowing towers, ruins, and ship masts for free.
- All challenge geometry, chests, and toys are restricted to the ~25 named POIs; the entire `SKYLINE` building-triangle mountain range and open ocean between POIs are empty.
- Existing physics toys deal virtually no contact harm, so they feel like benign puzzle buttons rather than volatile systemic tools.

**Core vision:** Do **not** build hand-wired puzzle rooms or pre-paired tool-to-lock recipes. Instead, make default free verbs (walking, jumping, dry climbing, bare H1 siphoning) genuinely hit friction everywhere by **independently scattering** three orthogonal layers across the **entire static world** (named POIs, `SKYLINE` building-mountains, and open ocean):
1. **Relic chests** (goals),
2. **Composable high-hardness (`H1–H5`) voxel architecture primitives** (situations), and
3. **Dual-purpose utility toys + harsh static hazard toys** (friction *and* leverage—harmful on naive approach, exploitable through chemistry and physics).

Because these layers roll independently with no hand-holding solvability guarantees, some locations will offer 4 creative improvised solutions, some will demand multi-step chains, and—like *PEAK*—**some really will be unsolvable with what is locally available**, rewarding hauling toys, packing the 80-unit LIFO tank from elsewhere, sculpting terrain, or coming back later.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- ***PEAK*-style climbing pressure (decoupled from health):** Shorten dry single-pitch climb reach to `~8–10 m`, add gentle idle hang drain and sharper overhang drain (`~3×`), while keeping `grip` strictly independent of `effective_health()` / `Exposure`.
- **Dozen+ scale composable challenge catalog (37 new primitives/hazards + 9 upgraded carryable toys = 46 building blocks):**
  - **24 composable C++ SDF voxel architecture primitives** (including large Sealed Seam Vaults, Open Hazard Dens, DK Bananza-inspired layered/vein/disk/cutaway/chute structures, and 4 Open-Ocean structure sub-variants).
  - **13 harsh, dual-purpose static hazard toys & interactive obstacles** (anchored area hazards + aimable/heavy physics toys like Spiky Thorn Vines, Industrial Wind Fan, Molten Slag/Lava Pool, High-Voltage Arc Pylon, Pressurized Cryo Vent, Heavy Steel Pit-Cap Toy, Oil Seep, Unstable Pressure Tank, Reactive Brittle Slab, Scalding Steam Leak, Electrified Steel Grate, Suspended Timber-Strut Load, and Weight-Tilting Balance Beam), plus direct contact harm on all 9 existing `ToyProp`s.
- **Unified whole-world scatter (POIs + `SKYLINE` + Open Ocean):** Bake voxel challenge primitives into `CityTerrain` SDF (visible in far LOD with zero pop-in) and stream `SKYLINE` / Open-Ocean chests, hazards, and toys through a deterministic rolling tile window (`~120 m` radius) around the player, integrated with `Pickups` and `ChestLocator`.
- **Preserve opening momentum:** Keep the Starter Pier (`Bloody Burn`) and the closest Anchor Sunken Island's accessible kickstart relic & starter toy trio (`DKB12-05`); make *everything else* across POIs, `SKYLINE`, and Open Ocean unguaranteed independent scatter.

### Non-Goals
- **Zero water/swimming puzzle gimmicks:** No underwater extraction, falling waterfalls, buoyancy tug-of-war, raft propulsion locks, or tide-cycle puzzles. (Open-Ocean structures are dry vertical/elevated concrete, steel, and rock formations rising *above* the sea.)
- **Zero moving-on-their-own or timed obstacle-course gimmicks:** No patrolling hazards, cycling timers, rotating drums, or moving rails. Everything sits **static and waiting** until the player, weight, or chemistry disturbs it.
- **Zero cooking, sonar/discovery gimmicks, or bespoke non-composable geometry:** No crafting/cooking pots, no new breadcrumb/sonar mechanics, no one-off architecture tricks that do not compose with universal voxel hardness/chemistry/physics.
- **Zero unbreakable (`Foundation-255`) challenge walls:** Every vault and barrier uses real `H1–H5` materials (`Mat.CONCRETE`/`Mat.BRICK` H3, `Mat.ROCK`/`Mat.RUSTED_STEEL` H4, `Mat.STEEL` H5, `Mat.GLASS`/`Mat.ICE`/`Mat.TIMBER` H2) so high-tier chemistry, blasts, or upgraded digging always obeys universal rules.
- **No pre-wired solvability guarantees outside Starter Pier / Anchor Island:** Never force a matching counter-toy to spawn next to a vault or hazard.

### Anti-Goals (Failure Modes to Prevent)
- **Walk-in holes on sealed vaults:** Any visual peek-gap or roof eye-socket intended to block player entry must be strictly `<= 0.45 m` (or `<= 0.50 m` horizontal shaft), well under the `0.70 m` (`2 × CAPSULE_RADIUS`) player capsule.
- **Spawn-time self-destruction:** Independent scatter must never cause hazard toys, oil seeps, lava, or fuel drums to detonate or burn each other down automatically before the player even arrives at a chunk.
- **Proxy bloat or chunk-entry hitching:** Scattering across hundreds of `SKYLINE` and Open-Ocean tiles must never pre-instantiate thousands of distant nodes at boot or stall frames with runtime `build_box` remeshes at `40 m`.
- **Breaking existing contracts:** Preserve `Player.state`, `Player.intent`, `Pickup` two-step open/claim flow, `ChestLocator`'s `Pickups.unopened_within()`, `Landmarks` unlimited-scoop behavior, and `ToyProp`'s `SiphonArea` / `receive_shot()` / carry-and-throw contracts.

---

## 3. Codebase Constraints

- **World scale & layout ([city_terrain.cpp](file:///home/jeremy/Development/Godot/flooded-city-tower/addons/dk_voxel/src/terrain/city_terrain.cpp)):** `WORLD_SCALE = 1.5` (`S = 1.5f`). The ~25 pre-computed POIs (`pois[]`) span `r = 56*S .. 490*S` (`~84 .. 735 m`). Outside `BLDG_FROM = 78*S` (`117 m`) and `poi_margin = 16*S` (`24 m`), `CityTerrain::skyline(x0, z0, x1, z1, out)` hashes a `BLDG_PITCH = 20*S` (`30 m`) `(gx, gz)` grid on demand: `triangle_ridge_field() >= 0.48` spawns leaning `SKYLINE` buildings (`~500–800` buildings across the playable disk), while `< 0.48` is open ocean.
- **C++ / GDScript boundary ([terrain_resources.cpp](file:///home/jeremy/Development/Godot/flooded-city-tower/addons/dk_voxel/src/terrain/terrain_resources.cpp)):** `CityTerrainGenerator` exposes deterministic queries (`get_pois`, `get_chest_spots`, `is_solid`, `get_material`) from an immutable `std::shared_ptr<const dkv::CityTerrain>`. Any new tile-site query (`get_tile_sites(gx, gz)`) must be pure, deterministic in `(seed, gx, gz)`, and thread-safe without mutating `CityTerrain`.
- **Voxel hardness & chemistry ([city_materials.tres](file:///home/jeremy/Development/Godot/flooded-city-tower/game/materials/city_materials.tres), `addons/dk_voxel/src/core/chemistry/rules/`):**
  - `H1`: `Rubble`, `Broken Concrete`, `Sand`, `Snow`, `Overgrowth`, `Foliage`, `Char`, `Foam`, `Sludge`.
  - `H2`: `Timber`, `Ice`, `Glass` (`shock_delta = 250°C`), `Fuel`, `Rubber`.
  - `H3`: `Concrete`, `Brick`, `Permafrost`, `Moss Stone`, `Weathered Stone` (cracked by Wet+Frost → `Rubble`, Oil+Fire blast power 3–4, or Thermal Shock `Δ500°C`).
  - `H4`: `Rock`, `Cliff Rock` (also currently accept Wet+Frost → `Rubble` & Thermal Shock `Δ500°C` in `city_materials.tres`), and **`Rusted Steel`** (immune to Wet+Frost and Thermal Shock; requires thick Oil+Fire power 4, explosives, or upgraded `CARVE_HARDNESS`).
  - `H5`: **`Steel`** (highest non-unbreakable hardness; immune to Wet+Frost and Thermal Shock; conductive & magnetic).
  - *Agent call (materials):* Leave `city_materials.tres` untouched so natural rock cliffs across the entire game keep their existing chemistry, and construct sealed vault outer shells strictly from **`H4 Rusted Steel` / `H5 Steel`** so `H3 Concrete`/`Brick`, `H2 Glass`, and `H2 Ice` seams have unmistakable chemical and visual contrast.
- **Climbing controller ([climb.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/player/climb.gd)):** `CAPSULE_RADIUS = 0.35`, `CAPSULE_HEIGHT = 1.8`, `CLIMB_SPEED = 2.2`, `OVERHANG_MIN_Y = -0.70` (~134°), `CLIMB_DRAIN = 0.11`, `GLASS_DRAIN = 0.38`, `WIND_STRIP_ACCEL = 18.0`, `angle_drain = 1.0 + overhang_t * 0.8`.
- **Existing reusable behaviours:**
  - [WindCone](file:///home/jeremy/Development/Godot/flooded-city-tower/game/behaviours/wind.gd) already pushes `Player` and `RigidBody3D`, strips climbers, dries voxels, carries chemistry dictionaries (`carry`), and fans fire downwind.
  - [Magnet](file:///home/jeremy/Development/Godot/flooded-city-tower/game/behaviours/magnet.gd) currently pulls steel `VoxelFragment`s and `Pickup`s within `9 m`, but does **not** yet pull metallic `ToyProp`s.
  - [Player](file:///home/jeremy/Development/Godot/flooded-city-tower/game/player/player.gd) carries any `ToyProp` via `nearest_carryable_toy()` (needs an explicit `carryable: bool` flag so `~120 kg` rigid-body toys like the Pit-Cap cannot be hand-carried).
- **Testing policy ([AGENTS.md](file:///home/jeremy/Development/Godot/flooded-city-tower/AGENTS.md)):** Write and run only targeted verification tests covering changed logic once full implementation is in place—never run full suites after every step.

---

## 4. Approaches Considered

1. **Approach 1 — C++ SDF Challenge Stamps + Rolling Tile-Window Scatter *(Chosen)*:**
   - Stamp all 24 composable voxel challenge primitives directly in C++ (`city_terrain.cpp`) for both POIs and `(gx, gz)` `SKYLINE` / Open-Ocean tiles, so every vault, spire, silo, and sea-stack is baked into the SDF and visible in far LOD with zero pop-in.
   - Expose `CityTerrainGenerator.get_tile_sites(gx, gz)` returning deterministic chest spots, Hazard Den interiors, pit-cap anchors, and flat/wall/ocean hazard/toy anchors for any `(gx, gz)` cell.
   - Keep pre-computed POI plans in `Pickups`/`ToyProps`/`WorldHazards` **and** stream `(gx, gz)` tiles in a rolling `~120 m` window around the player (proxies out to `~110 m`, live nodes at `40 m`, persistent per-run opened/cleared state keyed by deterministic site ID).
   - *Why chosen:* `SKYLINE` + Open Ocean spans hundreds of grid cells across `r = 117–750+ m`; SDF-baked geometry + rolling tile streaming gives true horizon-to-horizon scatter, zero pop-in, and constant memory/CPU cost.
2. **Approach 2 — Promote Inner `SKYLINE` Peaks Into Finite `pois[]` (No Tile Streaming):**
   - Materialize a capped budget (`40–60`) of inner `SKYLINE` buildings inside `pois[]` at seed boot and reuse one-shot `deal()`.
   - *Why rejected:* Leaves outer `SKYLINE` and Open Ocean empty, caps world scale arbitrarily, and inflates boot-time proxy counts.
3. **Approach 3 — GDScript Runtime Voxel Stamping (`build_box`) + Tile Scatter:**
   - Stamp vaults and structures in GDScript at `40 m` chunk arrival.
   - *Why rejected:* Structures vanish beyond `40 m` (breaking BotW sightline readability), visibly pop in on approach, and trigger chunk-remesh hitches.

---

## 5. Design Specification

### 5.1 *PEAK*-Style Climbing Tightening (`game/player/climb.gd`) *(User-Decided: Option B)*

Make height, steepness, and route-reading real systemic barriers everywhere without coupling climb grip to health/exposure:

| Parameter | Current | New Target | Effect |
|---|---|---|---|
| `CLIMB_DRAIN` | `0.11 /s` | **`0.24 /s`** | Dry vertical reach drops from `~20 m` to **`~9.0 m`** (at `2.2 m/s`, `~4.1 s` continuous vertical climb, or `~10–11 m` with one `Shift` lunge + clutch lunge). |
| `IDLE_HANG_DRAIN` *(new)* | `0.0 /s` | **`0.045 /s`** | Gentle *PEAK*-style baseline drain while clinging still (`~22 s` on a vertical wall, scaled by steepness), preventing infinite wall camping while still leaving plenty of time to scan a route. |
| Overhang drain multiplier (`angle_drain`) | `1.0 .. 1.8×` | **`1.0 .. 3.0×`** | Climbing under steep overhangs (`normal.y < 0`) drains up to `3×` faster (`~0.72 /s` moving, `~0.135 /s` hanging), turning inverted faces into genuine stamina black holes without fake hard-rejects. |
| `OVERHANG_MIN_Y` | `-0.70` | **`-0.70` (unchanged)** *(User-Decided)* | Keeps bumpy voxel overhangs forgiving to cling onto, while the `3×` overhang drain + `~9 m` reach turns inverted faces and wide cornices into genuine stamina traps. |
| Health / Exposure coupling | Decoupled | **Remains decoupled** | `grip` still refills to `1.0` on any walkable ledge or water; `effective_health()` stays dedicated to survival/vitality. |

---

### 5.2 Composable Voxel Architecture Primitives (`addons/dk_voxel/src/terrain/city_terrain.cpp`)

Replace `LOOKOUT_TOWER`, `HOLLOW_SHELL`, and `ICE_MONOLITH` with **24 composable C++ SDF primitives** grouped into 4 families. Every primitive runs through shared footing/headroom validators, expands `poi.bmin/bmax` cleanly, clears colliding decorative scatter, and emits typed **Site Anchors** (chest spot, interior hazard slot, cap-toy slot, or encased-toy slot) rather than pre-wired solutions.

**Global Geometry & Interaction Invariants (All 24 Primitives):**
- **Zero walk-in loopholes on sealed chambers:** All peek-slots, grates, and roof eye-sockets are strictly **`<= 0.45 m`** wide/tall (blocked to the `0.70 m` player capsule, open to sightlines, chemistry splashes, and `Magnet` pulls).
- **Magnet Heist Bypass & Solid-Wall Occlusion *(User-Decided: Option B)*:**
  - Fix `Player.nearest_interactable()` ([player.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/player/player.gd#L529-L534)) with a line-of-sight raycast from `camera.global_position` to chest center so **solid walls strictly block pressing `E`** (no looting through `1.0 m` steel walls).
  - **Open `<= 0.45 m` peek-slots and `Electrified Steel Grate` bar gaps *do* allow line-of-sight `E` looting:** pulling a vault chest up against the inside of a peek-slot or grate with `Charge + Steel` `Magnet` (stopping cleanly inside the slot/bars via a `0.55 m` chest slide radius so it doesn't clip through) rewards the hard-to-assemble Magnet combo with an intentional heist bypass!
- **Zero unbreakable walls:** Sealed outer shells use **`H4 Rusted Steel` / `H5 Steel`** (immune to Wet+Frost & Thermal Shock); structural towers/monoliths use `H3`–`H4` masonry/rock; reactive seams/weak faces use `H2` (`Glass`/`Ice`/`Timber`) or `H3` (`Concrete`/`Brick`).
- **Heights tuned to the `~9 m` *PEAK* climb budget:** Verticality primitives span **`10–16 m`** (`110–175%` of a single dry climb), guaranteeing that straight-up dry climbing runs dry unless you route ledges, spray boulder footholds, undermine stilts, or use a toy launch.
- **Structural Collapse Architecture *(C++ `VoxelWorld` Edit-Driven Cross-Section Sever — modeled directly on Donkey Kong Bananza's `VoxelBreakFragmentMapParts`)*:**
  - Instead of polling or running an error-prone 3D BFS (where 1 stray SDF corner voxel prevents collapse), `VoxelWorld` exposes a lightweight C++ registry `register_collapsible(id, support_aabb, upper_aabb, threshold = 0.10)` / `unregister_collapsible(id)` (populated for POIs at `lay()` and for active `SKYLINE`/Ocean tiles on tile enter/evict).
  - Inside `VoxelWorld`'s edit and chemistry-erasure paths (zero polling—runs strictly when voxels are removed!), for any registered collapsible whose `support_aabb` overlaps the erased AABB:
    - Scan **3 horizontal 2D cross-section slices** (`min_y`, `mid_y`, `max_y` of the intersection of the edit and `support_aabb`) across `support_aabb`'s `(W × D)` voxel footprint.
    - The moment **any slice's remaining solid ratio drops below `0.10` (`< 10%` solid)** at height `y_cut` (matching DK Bananza's `0.10f` threshold—snaps cleanly even if a tiny splinter remains!):
      1. Erase the remaining `< 10%` splinter stubs on the cut band `[y_cut - cell, y_cut + cell]` so nothing floats awkwardly.
      2. Tear the intact upper volume above `y_cut` (`upper_aabb` clipped to `y >= y_cut + cell`, chunked within `tear_box`'s `half <= 8.0 m` bound) via existing `VoxelWorld::tear_box()`, unregister the collapsible, and emit `terrain_detached(fragment: VoxelFragment, edit_center: Vector3)`.
  - `Bodies` connects to `world.terrain_detached`, wraps each fragment via `make(fragment)`, and for tall slender detached pieces (`height > 2.5 × max(width, depth)`) applies a gentle physical topple torque away from `edit_center` so undermined `FELLING_MAST` columns tip cleanly across gaps.
  - Microsecond cost (~100 voxel reads per overlapping edit), zero `FLOATING_ISLAND` false positives, crisp zero-pop-in far LOD, and forgiving 90%-cut feel!

#### Family 1 — Vaults, Enclosures & Breaches (6 Primitives)
1. **`GRAND_SEAM_VAULT` *(User-Sized: Large)*:** `7.5–9.0 m` wide × `5.0–6.0 m` tall closed 6-sided **`H4 Rusted Steel` / `H5 Steel`** hall (`>= 1.0 m` thick walls & solid roof). Features `0.40 m` vertical grated peek-slots on two faces and **one large (`3.0 × 3.0 m`) reactive breach face** rolled from `H3 Concrete/Brick`, `H2 Glass`, or `H2 Ice`. Interior chest sits at the back (`lock_mode = 0`—claimable by breaching the seam *or* Magnet-pulling it up to a peek-slot).
2. **`OPEN_HAZARD_DEN` (`BOTW-11`):** Large `6.5 × 5.0 × 6.5 m` `H4 Rusted Steel` / `H5 Steel` dome/bunker with a wide `2.6 × 2.8 m` walk-in doorway **and** two `0.45 × 0.45 m` roof eye-sockets (too small to drop into, ideal for pouring Fire/Oil/Frost/Magnet payloads from the roof). Emits **1–2 Interior Hazard Anchors** between the doorway and rear chest.
3. **`CONCENTRIC_MONOLITH` (`DKB12-22`):** Chunky `6.5 × 5.5 m` DK Bananza-style nested block encapsulating a chest (`lock_mode = 2`): outer `1.0 m` `H2 Ice` carapace → middle `0.8 m` `H2 Glass` (or oil-coated) shell → inner `0.8 m` `H3 Concrete` core. Demands sequential elemental switching (melt → thermal shock / blast → freeze-crack / blast).
4. **`BOOM_VEIN_MONOLITH` (`DKB12-34`, `DKB12-42`, `DKB34-03`):** Large `7.0 × 5.5 m` `H4 Rusted Steel` / `Rock` monolith concealing an interior chamber, threaded by a visible, continuous **`1.2 m`-wide `Mat.FUEL` + `Mat.RUBBLE` vein** snaking from an exterior fissure straight to the core wall. Igniting the exposed mouth chain-burns/blasts a tunnel directly in.
5. **`DOUBLE_DECK_DROP` (`DKB34-44`):** Two-story `6.0 × 8.5 m` ruin. Ground floor is fully sealed (`H4 Rusted Steel`/`H5 Steel` walls + `0.40 m` peek-slit); upper open deck has a flush **`H3 Concrete` or `H2 Glass` floor cap** directly above the sealed lower chest chamber.
6. **`ENCASED_TOY_CRUST` (`DKB12-36`, `DKB34-11`):** Compact `2.6–3.2 m` mound of resource-yielding `H2 Ice`, `H2 Timber`, or `Mat.FUEL` crust sealing a **carryable utility `ToyProp` anchor** (instead of a relic)—siphoning/melting your way in refills your LIFO tank and hands you a tool for harder nearby terrain.

#### Family 2 — Verticality, Overhangs & Structural Collapse (7 Primitives)
7. **`TALL_OVERHUNG_SPIRE` (`BOTW-25`, `BOTW-28`, `DKB12-41`):** `12–16 m` tall `H4` column with 1–2 tiny asymmetric rest nubs and a projecting **`1.5 m` flat horizontal cornice overhang** (`normal.y = -1.0 < -0.70`, plus `3×` overhang drain) crowning the summit chest.
8. **`SLICK_COLLAR_TOWER` (`DKB34-14`):** `11–15 m` masonry tower banded mid-way (`y = +5..8.5 m`) by a `3.5 m` collar of `Mat.GLASS` or `Mat.ICE` (slick climb denial; thermal-shock the glass, melt the ice, or launch clean over).
9. **`CANTILEVER_UNDERSIDE` (`DKB12-38`):** Projecting `6.0 m` `H4–H5` deck/balcony extending out over a sheer drop or open sea, with a grated alcove and chest tucked **underneath** its soffit (visible from below/side, missed by walking on top).
10. **`STILT_PLATFORM` (`DKB34-39`):** Unreachable `10–13 m` high `H4` platform (`<= 6 × 6 m` upper deck) supported on **4 slender `0.6 × 0.6 m` `H2 Timber` or `H3 Concrete` stilts**. Climb/launch up, *or* burn/blast/freeze-crack `>= 90%` of the stilt cross-section at any height so C++ `VoxelWorld` cross-section collapse snaps the deck loose as a falling `VoxelFragment` and drops the chest straight to ground level.
11. **`FELLING_MAST` (`BOTW-17`, `BOTW-39`):** Tall `9–12 m` slender `H2 Timber` column perched at the lip of a roof or cliff beside a chasm/perch, plus a chest or toy perched atop/across from it. Cutting/burning `>= 90%` of any cross-section slice triggers C++ cross-section collapse → `terrain_detached` + slender-column topple torque so the mast falls as a physical timber bridge!
12. **`HOLLOW_SILO` (`DKB34-37`):** `10–13 m` cylindrical `H4 Rusted Steel` / `Concrete` drum with a single narrow (`1.4 m`) entrance slot high near the top rim (`+8–10 m`) and a chest at the bottom or on an inner lip.
13. **`EXTERIOR_BUTTRESS` (`BOTW-12`):** Recessed chest pocket carved into the *exterior* upper flank of a perimeter wall, cliff, or `SKYLINE` parapet—invisible from inside the courtyard and reachable only by scaling/dropping along the outer face.

#### Family 3 — DK Bananza Layered Excavation, Shafts & Chutes (7 Primitives)
14. **`HARD_DISK_COLUMN` (`DKB12-06`):** `10–14 m` vertical tower alternating wide overhanging **`H5 Steel` armor disks** (`3.8 m` wide, every `2.5 m`) with narrower **soft `H1 Rubble`/`H2 Ice`/`H2 Timber` waist cores**. Overhanging disks block exterior climbing; carving/melting `>= 90%` of any soft waist slice triggers C++ cross-section collapse to drop the severed upper disks automatically or open interior steps.
15. **`TUNNELABLE_WALL` (`DKB34-43`):** Wide `9.0 × 6.0 m` `H5 Steel` / `Glass` wall (or walled pen around a chest) seated **directly atop a `1.8 m` bed of soft `H1 Sand` / `Rubble`**—looks impassable head-on, invites tunneling underneath or catapulting over.
16. **`CHECKERBOARD_LATTICE` (`DKB12-11`):** Thick `H3 Concrete` + `H1 Rubble` / `H2 Ice` 3D checkerboard barrier sealing an alcove or courtyard—slow to pick apart one voxel at a time, clears rapidly via wide AoE chemistry (`Oil+Fire`, `Wet+Frost`, or `Wind Fan` + element).
17. **`VERTICAL_DIG_SHAFT` (`DKB34-06`):** Deep `6–8 m` mound/pit packed with alternating `H1 Sand/Rubble` and `H2 Ice/Timber` baffles ending in a **`1.0 m` `H3 Concrete` floor cap** above the buried chest chamber—requires excavating down *and* bringing chemistry or explosives into the bottom of the pit.
18. **`CUTAWAY_ANTFARM` (`DKB34-34`, `DKB34-23`):** `5.5 m` wide × `2.5 m` deep × `11 m` tall three-sided `H4` vertical shaft with a full-height **`Mat.GLASS` front face** letting you read the entire vertical interior side-on (staggered `2.2–2.4 m` risers above base jump apex, interior hazard slot, top/bottom chest). Climb inside using sprayed boulder steps, shatter the glass face, or drop payloads from the open top.
19. **`SUNKEN_CAPPED_PIT` (`BOTW-06`):** `3.0 × 3.0 × 4.0 m` `H4 Rusted Steel` recessed shaft emitting a **Cap-Toy Anchor** flush across its mouth (covered by a `HeavySteelCapToy`, or occasionally an `H3` slab).
20. **`ANGLED_CHUTE` (`DKB12-53`):** Steep `35°` `H4` concrete trough aimed straight into a lower walled glass-roofed skylight or bunker pocket—roll/launch a `HeavySteelCapToy`, `FuelDrumToy`, or `RubberBumperToy` down the chute to smash or detonate the target around the corner.

#### Family 4 — Open-Ocean Structures (4 C++ SDF Stamps, Rising Above Sea Level)
Stamped into sparse Open-Ocean `(gx, gz)` tiles (`ridge < 0.48`, outside POI margins and Starter Pier lane), protruding `8–16 m` above `y = 0` so open-water crossings become a field of vertical dry challenges:
21. **`OCEAN_HIGHWAY_PYLON`:** `10–15 m` tall twin-column `H4 Concrete` overpass pier with a sheared cantilevered deck stub (`2–3` ledges, occasional underside soffit pocket, chest/hazard/toy anchors).
22. **`OCEAN_SEA_CAGE`:** Half-submerged `H4 Rusted Steel` / `H5 Steel` offshore lattice cage protruding `5–8 m` above the waterline with `<= 0.45 m` bar gaps and 1 reactive `H2 Glass`/`H3 Concrete` breach panel.
23. **`OCEAN_CRANE_GANTRY`:** `11–15 m` angled `H5 Steel` + `H2 Timber` jib crane rising from a concrete caisson, suspending a chest/load at the tip of its cantilevered boom (horizontal flat soffit underside, `normal.y = -1.0`).
24. **`OCEAN_SEA_STACK`:** Organic jagged `H4 Cliff Rock` arch/pillar rising `9–14 m` from the seabed with upper/underside dry shelves and occasional `H1 Sand`/`H2 Ice` pockets.

*(Total: **24 explicit C++ SDF primitive stamps** — 6 Vaults/Enclosures + 7 Verticality/Collapse + 7 DK Bananza Excavation/Shafts/Pits/Chutes + 4 Open-Ocean structures.)*

---

### 5.3 Harsh Dual-Purpose Static Hazard Toys & Interactive Obstacles (`game/world/hazards/` + `game/world/toys/`)

All 13 hazards/obstacles are **static until disturbed** (zero timers, zero patrol loops), obey universal chemistry (`receive_shot`, `VoxelWorld` chemistry, `WindCone`, `Magnet`, `Geyser`, `ChargedRubber`), and live under a clean shared lifecycle:
- **Anchored Hazards** extend a new lightweight base class `WorldHazard` (`Node3D`, `game/world/hazards/world_hazard.gd`) with distant proxy mode (`visibility_range_end = 85 m`), live activation within `Loot.NEAR` (`40 m`), `receive_shot()` splash hook (discovered via a shared `HAZARD_LAYER` or `ToyProp.BODY_LAYER` shape query so `SiphonSprayer` splashes hit them automatically!), and a `SiphonArea` (Layer 5) whenever they yield unlimited elemental scoops.
- **Physics / Heavy Hazard Toys** extend `ToyProp` (`RigidBody3D`), adding two clean exports on `ToyProp`:
  - `@export var carryable := true` (checked in `Player.nearest_carryable_toy()`)
  - `@export var magnetic := false` (added to group `&"magnetic_toy"`, pulled by `Magnet._find()` when non-frozen!)

| # | Name | Base Class / Anchor | Harsh Denial / Harm (Naive Approach) | Multiplicative Exploits & Ways Past (3–5+ Each) |
|---|---|---|---|---|
| 1 | **Spiky Thorn Vines** | `WorldHazard` (floor, doorway, wall, or pylon face) | Dense low-poly briar cluster (`Area3D`); walking or climbing into it deals sharp contact Injury (`12 HP` burst + `8 HP/s`) + brief outward snag knockback + detaches climb grip. | **Burn** away to ash with Fire/Brazier/Oil; **freeze-brittle** with Frost so any impact/shot shatters it; **spray a solid voxel bridge** right over it; **vault/bounce over** with Rubber/Steam/Wind; **blast** apart with FuelDrum/Oil; or **tunnel/climb around**. |
| 2 | **Industrial Wind Fan** | `ToyProp` (`toy_mass = 45`, `carryable = true` with slow heavy feel, `magnetic = true`, reuses `WindCone`) | Fierce static `12 m` gale (`strength = 2600`, strips climbers cleanly via `WIND_STRIP_ACCEL`, shoves players/props off ledges & out of doorways). | **Pick up / push / Magnet-pull** to re-aim as a gap/updraft booster; **shoot Fire/Frost/Oil into its cone** (`WindCone.carry` / downwind leap) to project elements `15+ m` into sealed peek-slots; **fan fires** across barriers; **block its flow** by spraying a `1.0 m` boulder windbreak (`DKB34-29`). |
| 3 | **Molten Slag / Lava Pool** | `WorldHazard` (anchored `2.8–4.0 m` glowing basin) | Rapid direct burn Injury (`18 HP/s`) + ignites `ChemBody` + radiates `>= 80°C` heat zone (`4.5 m`, builds `Exposure.heat` even in daylight!). | **Quench with Water or Frost** → solidifies permanently into walkable `H3 Rock` voxels (`world.build_sphere` / crust) **and** erupts a huge `14 m+` `Geyser` launch; **siphon unlimited high-heat Fire** (`800°C`); toss a `FuelDrum` in for instant demolition; superheat adjacent `Glass`/`Concrete` for Thermal Shock. |
| 4 | **High-Voltage Arc Pylon** | `WorldHazard` (anchored `2.4 m` coil) | Crackling `3.5 m` arc dome shocks any uninsulated player (`14 HP` + `11 m/s` violent radial knockback + `ChemBody.charged`) and electrifies nearby Steel/wet surfaces. | **Walk safely through on `Mat.RUBBER`** (sprayed Rubber pad or `RubberBumperToy`); **charge Steel** (`9 m` Magnet pull through vault peek-slots) or **Rubber** (`16 m` catapult); **siphon unlimited Charge**; disrupt wet conduction arcs with Frost/boulders. |
| 5 | **Pressurized Cryo Vent** | `WorldHazard` (anchored floor/wall nozzle) | Static sub-zero plume (`4.0 m` cone) deals direct frostbite Injury (`10 HP/s` + `Exposure.cold`) and continuously glazes nearby voxels slick with Frost/Ice (`slip_factor`). | **Plug/cap the nozzle with sprayed solid voxels** (raycast detects solid obstruction within `0.8 m` → muffles plume!); **siphon unlimited Frost** for Wet+Frost H3 cracking & Thermal Shock; **hit with Fire** to erupt a Steam Geyser. |
| 6 | **Heavy Steel Pit-Cap / Plate Toy** | `ToyProp` (`toy_mass = 120`, `carryable = false`, `magnetic = true`) | Massive `2.6 × 0.35 × 2.6 m` steel plate sealing `SUNKEN_CAPPED_PIT` mouths or blocking gaps; too heavy to carry by hand. | **Magnet-yank sideways** with `Charge + Steel`; **catapult clear** with `ChargedRubber` or `Blast`; **undermine rim voxels**; once loose, **Magnet-drag across a chasm as a bridge**, **drop onto Glass/Ice roofs or Spiky Vines to crush/flatten**, or **wedge as a blast/wind shield** (`DKB12-27`, `BOTW-19`). |
| 7 | **Oil Seep / Tar Basin** | `WorldHazard` (anchored `3.0–4.5 m` dark pool) | Coats player `oiled` (`1.0`, super slick climbing), halves walk speed (`0.55×`), and **detonates (`H4` blast)** if any fire or spark hits it while unfrozen. | **Freeze inert with Frost** (`OIL_FROST_GEL`) to walk straight across; **ignite from range** as a massive demolition charge against adjacent `H3–H4` walls; **siphon unlimited Oil/Fuel**; **bridge over** with sprayed voxels. |
| 8 | **Unstable Pressure Tank** | `ToyProp` (`toy_mass = 18`, `carryable = true`, `magnetic = true`) | Hair-trigger volatile tank on ledges/dens—sprinting contact (`speed > 5.5 m/s`), hard impact (`> 4.0 m/s`), Fire, or Charge triggers an immediate `H4` blast (`radius = 4.5 m`) + heavy knockback. | **Snipe from range** to breach nearby `H3–H4` vaults; **freeze-stabilize with Frost** (inert while frosted!) so you can walk past or carry it safely; gently **carry/roll** into a sealed seam or chute (`BOTW-37`, `PEAK` Mesa TNT). |
| 9 | **Reactive Brittle Floor Slab** | `WorldHazard` (static rigid walkway `2.5 × 0.25 × 2.5 m`) | Spans gaps or covers drops; completely static until body weight (`Player` or `> 30 kg` toy) steps on it, then cracks visibly and collapses `0.6 s` later into debris. | **Sprint cleanly across** before break; **reinforce** by spraying solid voxels underneath/onto it; **deliberately trigger** with a thrown toy or shot to drop hazards/open a shaft below (`PEAK` Kiln, `DKB12-14`). |
| 10 | **Scalding Steam Leak** | `WorldHazard` (anchored pipe jet, `4.5 m` plume) | Roaring scalding jet blocking narrow ledges/doorways—deals scald Injury (`12 HP/s`) + strong `14 m/s` push along jet axis. | **Ride its outer rim** (or while wet/cooled) as a permanent free vertical updraft; **quench with Frost** to freeze the nozzle shut into an Ice plug; **cap with sprayed voxels**; **deflect** with a Heavy Steel Cap. |
| 11 | **Electrified Steel Grate** | `WorldHazard` (`3.0 × 2.6 m` static vertical/horizontal steel bar frame, `0.40 m` bar spacing) | Live electrified grating sealing passages/vault fronts—shocks (`12 HP` + knockback) on contact, blocks `0.70 m` body, lets splashes, Magnet pulls, and line-of-sight `E` looting through open bar gaps. | **Insulate with Rubber** (spray Rubber pad over/under it to cross); **Magnet-pull** a chest or drum up to the bars and loot/grab through the gap; **siphon Charge** out of it to temporarily discharge (`6 s` window) or charge your own Steel/Rubber; **blast off its concrete mounts** (`H3`) to bypass; **bridge over**. |
| 12 | **Suspended Timber-Strut Load** | `WorldHazard` (heavy `80 kg` Steel/Fuel crate suspended beneath a burnable `H2` timber beam/strut) | Safe while undisturbed, hanging over a courtyard, skylight, or vault. | **Burn, blast, or siphon the timber strut** to release gravity—crushing `Glass`/`Ice` roofs beneath it, detonating (if Fuel variant) an `H4` seam below, or dropping a free heavy `Magnetic` crate/platform onto the floor (`BOTW-38`, `DKB12-52`). |
| 13 | **Weight-Tilting Balance Beam** | `WorldHazard` *(Agent call: real `VoxelFragment` `6.5 × 0.35 × 1.8 m` plank via `Bodies` pinned on a central `HingeJoint3D`)* | Static until weight lands on it; walking straight onto the far overhanging half tips you down into a drop/hazard (`DKB12-46`). | **Load heavy toys (`HeavySteelCap`, `FuelDrum`, `HeavyBattery`) or spray solid voxels directly onto the plank** (`SiphonSprayer` natively fuses shots onto `VoxelFragment`s, shifting mass & center-of-mass!) to counterweight it level or tilt the far end **upward** to reach an elevated ledge (`11–13 m` high); obeys universal voxel chemistry too! |

#### Contact Bite Upgrade on All 9 Existing Carryable `ToyProp`s
Every existing toy gains an explicit small proximity/contact hazard check (`_check_player_contact`, `4 Hz`) so *all* toys follow the dual-purpose rule:
- **`BlazingBrazier`, `CampfireToy`, `ShipBoilerToy` (when lit):** Stepping directly onto/into the flame bowl (`dist < 0.75 m` & player feet near/above bowl) deals `10 HP/s` burn Injury + applies `ChemBody.burning`. (Carrying at `carry_offset` stays safe!)
- **`SparkBoxToy`, `HeavyBatteryToy`:** Direct uninsulated touch (`dist < 0.85 m`, not held, player not standing on `Mat.RUBBER`) delivers a brief `6 HP` shock + `5 m/s` nudge + `ChemBody.charged` (`1.5 s` per-toy cooldown).
- **`CryoTankToy`, `IceCoreToy`:** Direct prolonged contact (`dist < 0.90 m`, not held) builds `ChemBody.frozen` + `Exposure.cold` (`+0.12/s`), slickening hands if you climb right after hugging it.
- **`FuelDrumToy` & `RubberBumperToy`:** Keep their existing explosive / bounce chaos (and add `magnetic = true` to `FuelDrumToy`, `BlazingBrazier`, `SparkBoxToy`, `HeavyBatteryToy`, `ShipBoilerToy` so `Charge + Steel` Magnet interacts seamlessly with metallic toys!).

---

### 5.4 Whole-World Independent Scatter & Rolling Tile-Window Streaming

#### 1. Unified `(gx, gz)` World Tile Grid (`city_terrain.cpp` & `terrain_resources.cpp`)
- Extend `CityTerrain::skyline(x0, z0, x1, z1, out)` into a unified grid evaluator over `BLDG_PITCH = 30 m` cells `(gx, gz)` (outside `BLDG_FROM = 117 m` and outside `poi_margin` around named POIs, plus keeping a clean `24 m` arrival corridor along the Starter Pier axis):
  - **`ridge >= 0.48` (`SKYLINE` building cell):** Generates the leaning building as today, **plus** deterministically rolls (`~35%` of buildings) one compatible voxel challenge primitive stamped onto its rooftop or outer wall flank (`GRAND_SEAM_VAULT` on wide roofs, `OPEN_HAZARD_DEN`, `TALL_OVERHUNG_SPIRE`, `SLICK_COLLAR_TOWER`, `CANTILEVER_UNDERSIDE`, `STILT_PLATFORM`, `TUNNELABLE_WALL`, `CUTAWAY_ANTFARM`, `SUNKEN_CAPPED_PIT`, `HARD_DISK_COLUMN`, `ENCASED_TOY_CRUST`, etc.).
  - **`ridge < 0.48` (Open-Ocean cell):** Deterministically rolls (`~14%` of open-ocean cells, spaced with min distance `>= 38 m` via hash priority) one of the 4 Open-Ocean primitives (`OCEAN_HIGHWAY_PYLON`, `OCEAN_SEA_CAGE`, `OCEAN_CRANE_GANTRY`, `OCEAN_SEA_STACK`), optionally compounding a second compatible upper anchor (e.g., an `OPEN_HAZARD_DEN` or `CANTILEVER_UNDERSIDE` atop a wide highway pylon).
- **C++ Binding (`CityTerrainGenerator.get_tile_sites(gx: int, gz: int) -> Dictionary`):**
  Pure deterministic query returning all spawn anchors inside tile `(gx, gz)`:
  ```
  {
    "tile": Vector2i(gx, gz),
    "domain": &"skyline" | &"ocean",
    "chests":       [{id: StringName, at: Vector3, tier: StringName, buried: bool, lock_mode: int, yaw: float, tilt: Vector2}],
    "hazards":      [{id: StringName, at: Vector3, normal: Vector3, yaw: float, slot: &"den_interior" | &"pit_cap" | &"floor" | &"wall" | &"overhang" | &"bridge_gap" | &"ocean_deck"}],
    "toys":         [{id: StringName, at: Vector3, approach: Vector3, slot: &"open" | &"encased"}],
    "collapsibles": [{id: StringName, support_aabb: AABB, upper_aabb: AABB, threshold: float}]
  }
  ```
- **POI Primitive & Anchor Upgrade (`place_natural_obstacles()`):**
  - Replace the 3 old POI stamps with the 20 non-ocean primitives above, increasing POI stamp budget from `0–1` to **`1–2` stamps on small POIs (`ISLAND`, `RUIN_CLUSTER`) and `2–3` stamps on large/high POIs (`SHIP`, `WALL`, `FLOATING_ISLAND`, `SPIRE`)** (respecting footprint clearance).
  - Expose POI hazard/cap/encased/collapsible anchors via `CityTerrainGenerator.get_poi_sites() -> Dictionary` (`{"hazards": Array, "collapsibles": Array}`, same schema as `get_tile_sites`) so POIs and tile-streamed cells feed the exact same GDScript spawning & `VoxelWorld.register_collapsible()` calls!
  - **Starter Pier & Anchor Island Preservation *(User-Decided)*:**
    - Starter Pier keeps `Bloody Burn` on the `y = 3.0` plinth.
    - Closest `ISLAND` (`anchor_idx`) keeps its 1 low-friction visible `Intake` chest + `ANCHOR_TRIO` (`brazier`, `rubber_pad`, `fuel_drum`) as today, while its *second* chest spot and any extra obstacle stamp use the new challenging primitives (so the player gets a 30-second kickstart *and* immediately sees a real sealed/guarded challenge on the very first island!).

#### 2. Rolling Tile-Window Streamer (`Pickups`, `ToyProps`, new `WorldHazards`)
Add `WorldHazards` (`game/world/world_hazards.gd`) as a child of `CityWorld` in [city_world.tscn](file:///home/jeremy/Development/Godot/flooded-city-tower/game/world/city_world.tscn) alongside `Landmarks`, `Pickups`, and `ToyProps`.

Shared rolling tile-window behavior (all 3 managers query `CityTerrainGenerator.get_tile_sites(gx, gz)` around active players at `2 Hz`):
- **Active window:** Tile radius `4` around each player (`4 × 30 m = 120 m`, ~49–64 tiles checked at `2 Hz`, cached in a `_loaded_tiles: Dictionary[Vector2i, Dictionary]` so each tile is queried from C++ **once** upon entry and evicted beyond `165 m` hysteresis).
- **Proxy vs. Live thresholds:**
  - Distant visual proxies spawn on tile entry (within `110 m` for visible chests, `85 m` for hazards & toys) with `visibility_range_end`.
  - Live interactive bodies (`Pickup`, `ToyProp`, `WorldHazard`) swap in once within `Loot.NEAR` (`40 m`) AND `world.is_area_ready(aabb, true)`.
- **Persistent per-run state:** Opened chests (`_opened_ids: Dictionary[StringName, bool]`), depleted/destroyed hazards (`_cleared_ids`, e.g., burned Spiky Vines, quenched Lava Pools, collapsed Brittle Slabs, detonated Pressure Tanks), and depleted/moved toys are recorded by deterministic `site_id` (`"tile_%d_%d_%d"`) so leaving and returning to a tile never respawns cleared obstacles or looted chests!
- **`ChestLocator` integration:** `Pickups.unopened_within(from, max_range)` iterates **both** static POI `plan` entries and active `_tile_chests` entries (since `DETECT_RANGE = 65 m` is strictly inside the `120 m` rolling window, every nearby `SKYLINE` and Open-Ocean chest pings seamlessly!).
- **Independent Roll & Anti-Self-Detonation Hygiene:**
  - Relics, primitives, hazards, and utility toys roll **independently** by `(seed, site_id)` with zero counter-toy pairing rules.
  - **Only structural slot matching** is respected (e.g., `pit_cap` slot spawns `HeavySteelCapToy`; `den_interior` spawns an interior-sized harsh hazard like Wind Fan / Lava Pool / Arc Pylon / Thorn Vines / Pressure Tank; `wall` spawns wall-clinging Thorn Vines / Cryo Vent / Steam Leak / Electrified Grate; `bridge_gap` spawns Brittle Slab / Balance Beam; `overhang` spawns Suspended Timber-Strut Load).
  - **Anti-self-detonation safety:** Keep `REACTIVE_SAFE_DIST = 6.0 m` *only* between auto-igniting sources (`LavaPool`, `BlazingBrazier`, `ArcPylon`, `SparkBox`) and instant-explosives (`FuelDrum`, `OilSeep`, `PressureTank`, `ThornVines`) at spawn time so chunks don't blow themselves up off-screen on arrival. (Once live, any player action can freely chain-detonate them!)

---

### 5.5 Readability, Art Style & Performance Guardrails

- **No artificial beacons:** All new hazards and obstacles use clean low-poly cel-shaded meshes (`_enforce_cel_materials`, matching existing `ToyProp`s), distinct silhouettes, and diegetic cues (glowing orange magma crust + heat shimmer on Lava Pools; spinning blades + air streaks on Wind Fans; crackling cyan arcs on Arc Pylons; jagged dark-crimson/violet thorny brambles on Spiky Vines; frosted white venting plume on Cryo Vents).
- **Zero-cost distant sleeping:** All `WorldHazard` scripts disable `_physics_process` in proxy mode; live proximity checks run at `4–10 Hz` (never heavy raycast storms every frame).
- **Hardness visual contrast:** `H4–H5` vault shells use dark `Steel`/`Rusted Steel`/`Rock` while reactive seams (`Glass`, `Ice`, `Concrete`, `Fuel` veins) use high-contrast material framing so players can *read* a sealed vault's seam from `40+ m` away.

---

## 6. What Is Left to the Builder

- **Exact primitive dimensions & SDF helper factoring:** Cleanly modularizing the 24 C++ SDF stamps in `city_terrain.cpp` (or splitting into a helper header `city_obstacles.inl`/`.cpp` compiled into `dk_voxel`) while preserving the `<= 0.45 m` peek-slot invariant, `H1–H5` hardness rules, and `10–16 m` verticality bands.
- **Exact low-poly procedural mesh & VFX construction** for the 13 hazards/obstacles (matching the existing cel-shaded procedural mesh style used in `game/world/toys/*.tscn` and `chest_visual.gd`).
- **Fine tuning of numeric dials** during playtesting: exact `SKYLINE` / Open-Ocean spawn rates (`~35%` / `~14%` starting targets), exact hazard DPS/knockback numbers, `IDLE_HANG_DRAIN` (`0.045/s`) and `CLIMB_DRAIN` (`0.24/s`) feel, and `Weight-Tilting Balance Beam` hinge torque/damping.
- **Targeted verification tests (per [AGENTS.md](file:///home/jeremy/Development/Godot/flooded-city-tower/AGENTS.md)):** After full implementation is in place, write and run focused verification scripts checking (1) C++ primitive geometry invariants (no `> 0.50 m` holes on sealed vaults, zero `Foundation-255` walls, `get_tile_sites` determinism across `SKYLINE` + Open Ocean), (2) zero spawn-time self-detonation across seeds, (3) *PEAK* climbing single-pitch height (`~8–10 m`) + overhang drain + health independence, and (4) core hazard chemistry exploits (Thorn Vines burn/freeze, Lava quench → Rock + Geyser, Wind Fan push + climb strip, Heavy Pit-Cap Magnet pull + non-carryable, Cryo Vent voxel-plug).
