# Uniform Carryable Landmark Toys & Zero-Self-Ignition Generation

**Date:** 2026-12-30  
**Status:** Approved  
**Builds On:** [2026-12-30-physics-toys-and-sandbox-scatter-design.md](2026-12-30-physics-toys-and-sandbox-scatter-design.md)  
**Parent GDD:** [flooded_city_tower_gdd.md](../../design-docs/flooded_city_tower_gdd.md)  
**Related Docs:** [archipelago-and-pois.md](../../design-docs/archipelago-and-pois.md), [elements-and-materials.md](../../design-docs/elements-and-materials.md)

---

## 1. Intent & The Why

Even after rebuilding the five scatter toys as non-voxelized low-poly `RigidBody3D` props, playtesting showed POIs—especially the Anchor Sunken Island and Smoldering Freighters—still erupting into island-wide fires and chain explosions on approach. Forensic investigation identified three root causes outside the new scatter toys:

1. **Voxel-stamping `Landmark` cores set POIs ablaze:** `Landmarks` places an `embers` core on every 3rd Sunken Island (starting with `islands == 0`, the Anchor Island) and a `boiler` core on every Ship deck. `Landmark` builds a replenishing `0.95 m` `Mat.CHAR` collar and stamps live flames (`fire_strength` + `500–900°C`) directly into terrain voxels—immediately igniting Island `CITY_OVERGROWTH`/`CITY_FOLIAGE` (`fire_spread = 0.9`), building `CITY_CHAR` window recesses, `LOOKOUT_TOWER` `CITY_TIMBER` stilts, and Ship `CITY_TIMBER` decks (`fire_spread = 1.0`, zero decay). The crawling wildfire then crosses the `10 m` toy buffer and detonates `FuelDrumToy`s.
2. **Legacy voxel `Loot` drums were still active:** `game/main.tscn` still hosts a `Loot` node (`game/world/loot.gd`) stamping raw voxel `Mat.FUEL` cylinders (`2` per Ship, `1` per Island & Seawall, `120°C` ignition, `5.5 m` explosion) with zero spacing from landmarks or toys.
3. **Downward probes & loose slope tolerance on physics toys:** `BlazingBrazier` and `SparkBoxToy` still cast `Vector3.DOWN` probes into the floor beneath their insulated feet/bases, and `ToyProps._is_flat()` allowed `~39°` slopes where tall cylinders could tip/roll into nearby flammables or steel on spawn.

**Design Principle (BotW Integrity):** Never paper over self-ignition by "freezing" or sleeping props until the player touches them. Every fire, boiler, cryo unit, battery, barrel, and terrain voxel must obey live physics and chemistry from frame 1. Instead, replace **all** remaining voxel-stamping reactive objects with **uniform, programmed, carryable low-poly `ToyProp` entities** whose interaction geometry (e.g., no downward fire/charge emission through their insulated bases) and flat, spaced placement rules make self-burning and self-exploding physically impossible at spawn—while preserving full emergent combos the moment the player carries, pushes, tips, splashes, or chains them.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **One Uniform `ToyProp` System (9 Carryable Toys Total):** Keep all 5 existing scatter toys (`BlazingBrazier`, `FuelDrumToy`, `RubberBumperToy`, `CryoTankToy`, `SparkBoxToy`) and convert all 4 elemental `Landmark`s (`embers`, `boiler`, `cryo`, `mast`) into carryable `RigidBody3D` `ToyProp` scenes (`CampfireToy`, `ShipBoilerToy`, `IceCoreToy`, `HeavyBatteryToy`) using the four user-provided low-poly `.glb` assets.
- **Zero Voxel-Stamping Reactive Objects:** Delete voxel-stamping `Landmark` (`game/world/landmark.gd`) and retire legacy voxel `Loot` `&"drum"` spawns (`game/world/loot.gd`), leaving zero reactive voxels stamped anywhere in the world.
- **Programmed Directional Reactions (No Downward Leaks):** Standing fire toys (`BlazingBrazier`, `CampfireToy`, `ShipBoilerToy`) and electric toys (`SparkBoxToy`, `HeavyBatteryToy`) emit heat/charge only from their flame bowl / firebox / terminals (sideways & upward in local space—so upright bases never burn grass/wood or electrify steel decks beneath them, while carrying them against a wall/stilt/ice block or tipping them sideways triggers immediate voxel reactions!).
- **Landmark-Tier Unlimited Siphon Scoops:** Add `max_scoops < 0` (unlimited scoops) support to `ToyProp` so the 4 landmark-tier toys remain reliable infinite POI elemental sanctuaries (and haulable raft hearths/batteries/coolers!). `CampfireToy`, `ShipBoilerToy`, and `HeavyBatteryToy` sink/extinguish if abandoned to the flood; `IceCoreToy` floats indefinitely as a living iceberg that freezes sea-ice floes around itself.
- **Cracked-Ice Voxel Texture:** Wire the user-provided `ice_crack` PBR texture set (`basecolor`, `normal`, `roughness`, `ambientOcclusion`) onto `Mat.ICE` in `game/materials/city_materials.tres` so the sea-ice voxels `IceCoreToy` freezes around itself (and `ICE_MONOLITH`) display crisp cracked ice.
- **Safe Flat Placement for Landmarks & Scatter Toys:** Upgrade `Landmarks` placement and tighten `ToyProps` flatness/clearance so all 9 toys spawn upright on stable ground, clear of walls/towers/chests and strictly `>= 10 m` from reactive pairs (`FuelDrumToy` vs. any fire/electric toy).
- **Live-World Verification:** Validate both static placement invariants across seeds AND a focused live-chemistry/physics soak test on the Anchor Island and a Freighter proving zero unintended fires or explosions occur without player input.

### Non-Goals
- No C++ `dk_voxel` terrain or chemistry rule changes (no `tools/build.sh` rebuild required).
- No "freeze until player touches" or "ignore fire until interacted with" hacks.
- No removing `Loot` `&"slab"` concrete overhangs (they are non-reactive structural rubble).
- No changes to `Player` carry controls (`Ctrl`), `SiphonSprayer` mechanics, or the 3 modular voxel obstacles (`LOOKOUT_TOWER`, `HOLLOW_SHELL`, `ICE_MONOLITH`).

### Anti-Goals (Failure Modes to Prevent)
- **Self-burning POIs:** Any grass, timber deck, building window, or `LOOKOUT_TOWER` catching fire on approach without player action.
- **Self-exploding POIs:** Any `FuelDrumToy` (or leftover voxel drum) detonating on spawn or from creeping fire.
- **Non-uniform landmark handling:** Any of the 4 landmark toys failing to work with `Ctrl` carry/drop, walk-pushing, `SiphonArea`, sprayer shots, distant `85 m` proxies, or terrain-ready freeze guarding.
- **Broken atmosphere/exposure/weather hooks:** Breaking `PoiAtmosphere` distant smoke plumes/storm arcs, `Exposure` warmth/cooling, or `Weather` Heatwave flare shielding.

---

## 3. Constraints

- **User-Provided Low-Poly Assets (Copy into `game/world/toys/assets/`):**
  1. **Campfire (`embers`):** From `/home/jeremy/Pictures/slops/low poly/CozyCampfirePack-Free/glb/`:
     - `Campfire_StoneRing_Burning.glb` → `game/world/toys/assets/campfire_burning.glb`
     - `Campfire_StoneRing_Unlit.glb` → `game/world/toys/assets/campfire_unlit.glb`
     - *(Verify embedded vs. external textures; copy only the required `.glb` files—and external textures if referenced—so Godot imports them cleanly with zero missing-texture warnings.)*
  2. **Ship Boiler (`boiler`):** From `/home/jeremy/Pictures/slops/low poly/PSX_Heavy_Duty_Boiler_Room_v1.2_GLB/Models/GLB/01_Boilers_Machines/`:
     - `boiler_firetube.glb` → `game/world/toys/assets/boiler_firetube.glb`
     - *(Copy referenced textures from `Textures/` only if not embedded in the `.glb`.)*
  3. **Ice Core (`cryo`):**
     - `/home/jeremy/Development/Blender/ice_piece/ice_piece.glb` → `game/world/toys/assets/ice_piece.glb`
  4. **Heavy Battery (`mast`):**
     - `/home/jeremy/Pictures/slops/low poly/barel/Car Battery by J-Toastie - hLVNyFYOOX.glb` → `game/world/toys/assets/car_battery.glb`
  5. **Cracked-Ice Voxel Texture (`Mat.ICE`):**
     - From `/home/jeremy/Development/Unity/RayTraceVoxel/Assets/Textures/terrain_textures_vol2/ice_crack/`: convert `T_ice_crack_basecolor.tga`, `T_ice_crack_normal.tga`, `T_ice_crack_roughness.tga`, and `T_ice_crack_ambientOcclusion.tga` to `.png` under `game/materials/textures/ice_crack/` and assign them to `Mat.ICE` (`id="5"`) in `game/materials/city_materials.tres` *(my call: PNG conversion avoids committing ~40 MB of uncompressed TGA files while keeping identical PBR quality)*.
- **Cel Pipeline Compliance:** All imported `.glb` visuals must sit under the `Visual` node so `ToyProp._enforce_cel_materials()` strips any stray imported colliders and clamps `StandardMaterial3D` surfaces to `roughness <= 0.80`, `metallic = 0.0`, `SPECULAR_DISABLED` (below `leaf_seed.glsl`'s `0.91` threshold).
- **Existing Collision Layers (Unchanged):**
  - Layer `1` (bit `1`): Voxel terrain & fragments.
  - Layer `2` (bit `2`): `Player` (`collision_mask = 13`).
  - Layer `3` (bit `4`): All 9 `ToyProp` `RigidBody3D` roots (`BODY_LAYER = 4`, `BODY_MASK = 15`).
  - Layer `5` (bit `16`): All 9 `ToyProp` `SiphonArea` nodes (`SIPHON_LAYER = 16`, `collision_mask = 0`).
- **Streaming Boundary:** `Landmarks` (like `ToyProps`) renders distant `proxy_mode = true` silhouettes out to `85 m` (`PROXY_RANGE`) and swaps to live `RigidBody3D` bodies within `Loot.NEAR` (`40 m`) once terrain collision is ready. Unvisited `cryo` proxies float upward with `city.flood.level` instead of being flood-deleted; the other 3 landmark proxies drown normally once submerged.
- **Targeted Testing (`AGENTS.md`):** Run only focused verification tests once the whole implementation is in place.

---

## 4. Approaches Considered

### Round 1 — How to Eliminate Self-Burning & Self-Exploding Without Freezing Hacks
1. **Terrain-Baked Fireproof Stone Hearths in C++:** Keep `Landmark` stamping burning `Mat.CHAR` voxels, and bake `~3.8 m` low-conductivity stone firebreak pads into `city_terrain.cpp`.
   - *Trade-off:* Requires C++ terrain edits/rebuilds and still leaves fragile voxel-chemistry coupling on every POI layout.
2. **Runtime Firebreak Stamping in GDScript:** Carve/stamp `3.5 m` concrete discs at runtime on `40 m` load.
   - *Trade-off:* Pops visually at `40 m` and risks slicing into `LOOKOUT_TOWER` stilts or walls.
3. **Programmed Low-Poly Landmark Toys *(Selected)*:** Replace all voxel-stamping `Landmark`s and legacy `Loot` drums with programmed low-poly `ToyProp` entities whose own logic prevents downward fire/charge spreading.
   - *Trade-off:* Cleanest *BotW* behavior, zero C++ changes, full behavioral control per prop, and every landmark becomes a tactile physics object.

### Round 2 — Structuring the Unified Carryable Toy Roster
1. **Option 1 — 9 Uniform Carryable `ToyProp`s with Landmark-Tier Unlimited Scoops *(Selected)*:**
   - Keep all 5 existing scatter toys (`BlazingBrazier`, `FuelDrumToy`, `RubberBumperToy`, `CryoTankToy`, `SparkBoxToy`) in `ToyProps`, and convert all 4 `Landmark`s (`CampfireToy`, `ShipBoilerToy`, `IceCoreToy`, `HeavyBatteryToy`) into carryable `ToyProp` subclasses spawned by `Landmarks` with `max_scoops = -1` (unlimited scoops until drowned).
   - *Trade-off:* Slightly larger roster (9 scenes, with landmark vs. scatter siblings for fire/cryo/electric), while keeping every existing asset and preserving POIs' distinct infinite elemental sanctuaries + distant smoke plumes.
2. **Option 2 — Lean Merged Roster (6–7 Toys, Replacing Overlapping Assets):**
   - Retire `crystal_pillar.glb` and `6v_battery.glb` (and optionally `brazier_standing.glb`) in favor of one silhouette per element.
   - *Trade-off:* Smaller roster, but discards already-tuned scatter toy models and blurs the visual distinction between finite scatter pickups and infinite POI landmarks.

---

## 5. Detailed Design

### 5.1 Shared `ToyProp` Upgrades (`game/world/toys/toy_prop.gd`)

1. **Unlimited Scoop Support (`max_scoops < 0`):**
   - Treat `max_scoops < 0` as unlimited siphon capacity:
     - `can_siphon()` returns `not proxy_mode and not depleted and (max_scoops < 0 or scoops_left > 0) and is_instance_valid(city)`.
     - `siphon_scoop()` only decrements `scoops_left` and checks `scoops_left <= 0` when `max_scoops >= 0`.
     - Add helper `has_unlimited_scoops() -> bool` (`return max_scoops < 0`) so subclasses (e.g., `IceCoreToy`) cleanly check scoop consumption.
2. **Uniform Carry & Physics:**
   - All 9 toys inherit `ToyProp` (`extends RigidBody3D`), so `Player.nearest_carryable_toy()`, `Ctrl` hold/release, walk-pushing, `SiphonSprayer` siphoning/shot knockback, `Geyser` / `Blast` impulses, buoyancy/sinking, terrain-ready freeze guard, and `proxy_mode` work identically across all 9 toys.
   - Allow per-toy `@export var carry_offset`, `@export var toy_mass`, `@export var buoyant`, `@export var upright_torque`, and `@export var sink_despawn_depth := 8.0` so larger landmark toys sit comfortably in front of the camera when carried without blocking the entire screen *(my call)*.
   - **Buoyant Water Hook:** In `ToyProp._physics_process()`, call a virtual `_on_floating(depth: float, dt: float)` hook when `buoyant == true` and `depth > 0.0` (parallel to `_on_submerged()` for sinking toys) so `IceCoreToy` can freeze surrounding sea-ice crusts cleanly while floating *(my call)*.
3. **Cel Material Enforcement on Swappable Visuals:**
   - `ToyProp._enforce_cel_materials(visual_root)` already walks all descendants of `Visual`, so multi-state meshes (like `CampfireToy`'s `LitModel` and `UnlitModel` both living under `Visual`) are automatically cel-clamped and stripped of stray GLB colliders in one pass.

---

### 5.2 Removing Downward Leaks from Existing Toys & Retiring Legacy `Loot` Drums

1. **Retire Legacy Voxel `Loot` `&"drum"` (`game/world/loot.gd`):**
   - Remove `&"drum"` from `Loot.deal(g)` and `Loot._spawn(e)` (keep `&"slab"` concrete overhangs untouched). Zero voxel `Mat.FUEL` cylinders are ever stamped into the world again; every explosive barrel in the game is a programmed `FuelDrumToy`.
2. **Directional Fire Probes on `BlazingBrazier` (`game/world/toys/blazing_brazier.gd`):**
   - Replace the world-axis probe list (which included `[base, Vector3.DOWN, 0.7]`) with **local-space bowl probes** originating from `global_position + global_basis.y * heat_origin_y` (`0.55 m` for `BlazingBrazier`):
     - 4 local horizontal rays (`global_basis.x`, `-global_basis.x`, `global_basis.z`, `-global_basis.z`, length `side_probe_len = 0.85 m`) + 1 local upward ray (`global_basis.y`, length `top_probe_len = 0.55 m`).
     - **Never probe local `-global_basis.y` (downward through the insulated base/legs)!**
     - Result: standing upright on grass (`OVERGROWTH`), timber planks (`TIMBER`), or stone NEVER ignites the floor below; carrying it up against an `ICE_MONOLITH`, a `LOOKOUT_TOWER` stilt, or tipping it over sideways DOES melt/ignite immediately!
   - Expose clean `@export` parameters on `BlazingBrazier` so `CampfireToy` and `ShipBoilerToy` can extend it directly without duplicating logic *(my call)*:
     - `@export var windproof := false` (when `true`, immune to Blizzard squall extinguishing)
     - `@export var warm_reach := 6.0` (used by `Exposure._fire_near()`)
     - `@export var fuel_ignite_reach := 1.8`
     - `@export var geyser_scale := 1.0`
     - `@export var heat_origin_y := 0.55`
     - `@export var side_probe_len := 0.85`
     - `@export var top_probe_len := 0.55`
     - `@export var heat_radius := 0.85`
     - Support optional `Visual/LitModel` + `Visual/UnlitModel` toggle inside `_apply_lit_visuals()` so `CampfireToy` swaps cleanly between burning and unlit stone-ring meshes!
3. **Directional Steel Probes on `SparkBoxToy` (`game/world/toys/spark_box_toy.gd`):**
   - Remove the `Vector3.DOWN` probe! Cast local-space horizontal (`±global_basis.x`, `±global_basis.z`, length `side_probe_len = 0.85 m`) + local upward (`global_basis.y`, length `0.6 m`) rays from terminal height (`global_position + global_basis.y * terminal_origin_y`, default `0.45 m`).
   - Result: sitting upright on a `STEEL` / `RUSTED_STEEL` Ship deck or Spire collar NEVER passively electrifies or Joule-heats the deck below; carrying it up against a steel beam/wall, tipping it over, or spraying it with water DOES electrify steel immediately!
   - Expose clean `@export` parameters on `SparkBoxToy` so `HeavyBatteryToy` can extend it directly *(my call)*:
     - `@export var rubber_reach := 2.2`
     - `@export var fuel_reach := 1.5`
     - `@export var terminal_origin_y := 0.45`
     - `@export var side_probe_len := 0.85`
     - `@export var water_arc_radius := 2.2`
4. **Configurable Cryo Parameters on `CryoTankToy` (`game/world/toys/cryo_tank_toy.gd`):**
   - Expose clean `@export` parameters so `IceCoreToy` can extend it directly *(my call)*:
     - `@export var cooling_reach := 6.0` (used by `Exposure._cold_near()` and `Weather._near_cryo()`)
     - `@export var flare_shade_immune := false` (when `true`, keeps cooling and shielding the floor during Heatwave flares even under open sky!)
     - `@export var shatter_on_blast := true` and `@export var shatter_on_impact := true`
     - `@export var sea_ice_on_submerge := true`
     - When `has_unlimited_scoops()` is true, firing a frost burst on fire shot does not decrement `scoops_left` or deplete (enforce a `1.5 s` frost-burst cooldown so rapid fire shots don't spam element spheres).

---

### 5.3 The Four New Carryable Landmark `ToyProp` Scenes

All 4 new scenes live in `game/world/toys/` alongside the existing 5, inherit `ToyProp` (via the 3 element base classes above), join the exact same gameplay groups (`&"brazier_toy"`, `&"cryo_toy"`, `&"spark_box_toy"`), and set **`max_scoops = -1`** (unlimited siphon scoops):

| Scene & Script (Base Class) | Model Asset (`game/world/toys/assets/`) | Physics & Carry Defaults *(my call)* | Exact Programmed Rules & Interactions |
|---|---|---|---|
| **`campfire_toy.tscn`** (`CampfireToy extends BlazingBrazier`) | `campfire_burning.glb` (`Visual/LitModel`) + `campfire_unlit.glb` (`Visual/UnlitModel`) | `toy_mass = 22.0`, `buoyant = false`, low CoM (`y = 0.14`), wide flat cylinder collider, `carry_offset = (0, -0.32, -1.85)` | **Replaces `embers` on Sunken Islands.** Starts `lit = true`, `windproof = false` (sputters out after `2.0 s` if unsheltered in a Blizzard squall and swaps to `UnlitModel`; relights on fire/charge shot once sheltered or squall ends!). `warm_reach = 6.5 m`, `fuel_ignite_reach = 1.8 m`, `heat_origin_y = 0.42 m`, `side_probe_len = 0.85 m`, `geyser_scale = 1.0`. **Never probes downward**—sits peacefully on grass or timber! Submerged (`depth > 0.35 m`): erupts one Steam Geyser and extinguishes (swaps to `UnlitModel`) before sinking. |
| **`ship_boiler_toy.tscn`** (`ShipBoilerToy extends BlazingBrazier`) | `boiler_firetube.glb` | `toy_mass = 36.0`, `buoyant = false`, low CoM (`y = 0.30`), fitted box/cylinder collider, `carry_offset = (0, -0.38, -2.15)` | **Replaces `boiler` on Smoldering Freighters.** Starts `lit = true`, **`windproof = true`** (enclosed furnace—stays burning even through Blizzard squalls!). `warm_reach = 8.0 m`, `fuel_ignite_reach = 2.2 m`, `heat_origin_y = 0.80 m`, `side_probe_len = 1.15 m`, `geyser_scale = 1.0` *(my call: matches `Geyser.erupt()`'s `1.0` clamp without modifying calibrated `14 m` geyser physics)*. **Never probes downward**—sits safely on the Ship's `CITY_TIMBER` deck! Submerged (`depth > 0.55 m`): erupts full Steam Geyser and extinguishes. |
| **`ice_core_toy.tscn`** (`IceCoreToy extends CryoTankToy`) | `ice_piece.glb` | `toy_mass = 26.0`, **`buoyant = true`** (floating iceberg—survives the flood indefinitely!), `float_height = 0.45`, low CoM, `carry_offset = (0, -0.30, -1.95)` | **Replaces `cryo` on Fractured Seawalls.** `cooling_reach = 7.5 m`, **`flare_shade_immune = true`** (shields players & nearby floor from Heatwave flares even outdoors, matching the old Cryo-Vault landmark!). `shatter_on_blast = false`, `shatter_on_impact = false`. **Floating Sea-Ice Floe Generation:** When live, unheld, and floating (`depth > 0.15 m`), `_on_floating()` checks a `4.0 s` cooldown and whether `SeaIce` already has a live crust within `2.4 m` horizontally (`SeaIce.has_crust_near(pos, 2.4)` *(my call)*); if open water, calls `city.sea_ice.crust(global_position, [get_rid()])` without consuming scoops, forming a floating cracked-ice `Mat.ICE` voxel floe around/under itself without flooding `Bodies`' piece budget! Fire/hot shot → `3.0 m` Frost Burst (`1.5 s` cooldown, never depletes). Unlimited frosty `Mat.SNOW` scoops. |
| **`heavy_battery_toy.tscn`** (`HeavyBatteryToy extends SparkBoxToy`) | `car_battery.glb` | `toy_mass = 28.0`, `buoyant = false`, low CoM (`y = 0.18`), fitted box collider, `carry_offset = (0, -0.30, -1.90)` | **Replaces `mast` on The Beacon Spire.** `rubber_reach = 2.8 m`, `fuel_reach = 1.8 m`, `terminal_origin_y = 0.50 m`, `side_probe_len = 0.95 m`, `water_arc_radius = 2.8 m`. **Never probes downward**—sits cleanly on steel Spire collars without passive Joule-heating! Water shot → `2.8 m` electric arc burst; submerged → periodic `FloodHazards` charge pulse; unlimited charged `Mat.RUBBLE` scoops. |

---

### 5.4 `Landmarks` Refactor & Consumer Updates (`landmarks.gd`, `poi_atmosphere.gd`, `exposure.gd`, `weather.gd`)

1. **Refactor `Landmarks` (`game/world/landmarks.gd`) & Delete `game/world/landmark.gd`:**
   - Map the 4 landmark kinds directly to the 4 new `ToyProp` scenes:
     ```gdscript
     const SCENES := {
         &"embers": preload("res://game/world/toys/campfire_toy.tscn"),
         &"boiler": preload("res://game/world/toys/ship_boiler_toy.tscn"),
         &"cryo": preload("res://game/world/toys/ice_core_toy.tscn"),
         &"mast": preload("res://game/world/toys/heavy_battery_toy.tscn"),
     }
     const DROWN_HEIGHT := 0.7
     ```
   - **Distant Silhouette Proxies (`85 m`):** Mirror `ToyProps.lay()` / `_process()` / `_spawn()` in `Landmarks`—spawn `proxy_mode = true` instances under a `Proxies` child with `visibility_range_end = 85.0`, despawn drowned non-buoyant proxies (`embers`, `boiler`, `mast`), and **keep unvisited `cryo` proxies floating on `city.flood.level`** (updating `proxy.position.y` and `plan[idx].at.y` whenever `city.flood.level > at.y`) so visited and unvisited `IceCoreToy`s consistently survive the rising flood. Swap to live `RigidBody3D` `ToyProp` instances at `Loot.NEAR` (`40 m`) once terrain collision is ready (or immediately for floating `cryo` above deep water where terrain collision is not underfoot!).
   - **Safe Flat Footing Validation in `Landmarks._stand()`:**
     - Upgrade `_stand(g, box, chests, kind)` so landmark props never spawn on sharp peaks, inside a `LOOKOUT_TOWER`, overlapping a chest, or jammed right against a flammable wall:
       - Scan center-outward rings (`ring = 0..7`, `8` angles per ring, plus lower/mid plaza elevation scan on Islands so `embers` prefers the open terrace rather than perched on a narrow ruined-building ledge!).
       - Require: dry (`y >= 1.2 m`), clear headroom (`+0.7 m` and `+1.6 m` open air), **flatness** (`4` cardinal neighbors at `0.55 m` within `<= 0.35 m` delta — relaxed to `<= 0.45 m` on listed Ships *(my call)*), `>= 2.5 m` from chests, and for hot landmarks (`embers`, `boiler`) **horizontal clearance at bowl height (`y + 0.5..1.1 m`)** of at least `1.5 m` from vertical `TIMBER`/`ICE`/`SNOW` walls (so side probes never touch a `LOOKOUT_TOWER` stilt or `ICE_MONOLITH` at spawn!).
       - Keep a safe fallback scan if a tight Spire/Ship layout needs wider ring search so every POI that gets a landmark still spawns one cleanly.
     - Keep `Landmarks.deal(g)` returning `Array[Dictionary]` with `{kind: StringName, at: Vector3}` (plus optional `approach: Vector3`) so `PoiAtmosphere` and `ToyProps.deal(g)` continue working seamlessly!
   - **Remove `game/world/landmark.gd`:** Delete the old voxel-stamping `Landmark` script completely.
2. **Atmosphere (`game/look/atmosphere/poi_atmosphere.gd`):**
   - Replace `Landmark.CORE` references with `Landmarks.DROWN_HEIGHT` (`0.7`) for `boiler`, `embers`, and `mast`.
   - Keep `cryo` mist alive as its `IceCoreToy` floats upward (`pos.y = maxf(pos.y, flood_level)` instead of marking `dead = true` when flooded), and track live landmark `ToyProp` positions so smoke/mist follows if carried and pauses if extinguished or drowned *(my call)*.
3. **Exposure (`game/player/exposure.gd`):**
   - In `_fire_near()`: iterate `&"brazier_toy"` and use each toy's `warm_reach` (`maxf(FIRE_REACH, b.warm_reach)`). Because `CampfireToy` and `ShipBoilerToy` extend `BlazingBrazier` and join `&"brazier_toy"`, they warm the player automatically—even when carried onto a raft!
   - In `_cold_near()`: iterate `&"cryo_toy"` and use each toy's `cooling_reach` (`maxf(COLD_REACH, c.cooling_reach)`). Delete the obsolete `child is Landmark` loop.
4. **Weather (`game/run/weather.gd`):**
   - In `_near_cryo()`: iterate `&"cryo_toy"` and use `FLARE_RADIUS + maxf(3.0, c.cooling_reach * 0.5)` so `IceCoreToy` shields the surrounding floor from `160°C` Heatwave flares just like the old Cryo-Vault (and follows the player if carried!). Delete the obsolete `child is Landmark` loop.
   - In `_quench_exposed_fires()`: remove the obsolete `city.landmarks.source_at()` check (since landmarks no longer stamp burning terrain voxels; `CampfireToy` and `BlazingBrazier` handle Blizzard squalls natively in `_tick_live()`, and `ShipBoilerToy` has `windproof = true`).
   - In `_resolve_strike()`: keep lightning charging nearby `RubberBumperToy`s and **never** targeting `FuelDrumToy`s.

---

### 5.5 Tightening `ToyProps` Scatter Rules (`game/world/toy_props.gd`)

1. **Stricter Flatness for Standing/Rolling Toys *(my call)*:**
   - Tighten `FLAT_MAX_DELTA` from `0.45 m` (`~39°`) to **`0.28 m` (`~27°`)** on non-ship POIs (keeping **`0.40 m`** on listed `ship` decks which roll `15–22°`) so tall cylinders (`BlazingBrazier`, `FuelDrumToy`) never tip over or roll downhill on spawn.
2. **Horizontal Side-Wall Clearance & Wider Reactive Separation:**
   - Keep `REACTIVE_SAFE_DIST = 10.0 m` between `fuel_drum` and any fire/electric toy OR landmark (`&"embers"`, `&"boiler"`, `&"mast"`).
   - Keep `MIN_SPACING = 4.0 m` between all toys **including against `Landmarks.deal(g)` positions** (so a scatter toy never spawns on top of a `CampfireToy`, `ShipBoilerToy`, `IceCoreToy`, or `HeavyBatteryToy`!).
   - For `brazier` and `spark_box`, simplify `is_footing_safe_for()` to check the **side/top clearance ring at bowl/terminal height (`y + 0.35..1.1 m`, radius `1.5 m`)** against `TIMBER`/`ICE`/`SNOW` (for `brazier`) and `STEEL`/`RUSTED_STEEL` (for `spark_box`) — because standing on grass or steel floor no longer leaks downward, `brazier` can even sit naturally on grass clearings as long as no `TIMBER` stilt or `ICE_MONOLITH` wall is touching its bowl, and `spark_box` can sit naturally on Ship/Spire steel decks as long as no vertical steel wall touches its terminals! *(Keep `TIMBER_CHEST_SPACING = 5.0 m` for `brazier` so braziers still spawn respectfully clear of `LOOKOUT_TOWER` stilts.)*

---

### 5.6 Verification Plan (Targeted, Run Once After Implementation per `AGENTS.md`)

Extend [tests/verify_toys_and_scatter.gd](../../../tests/verify_toys_and_scatter.gd) (or add a focused companion check) to verify:
1. **Static Placement Invariants (across 5 seeds):**
   - Zero `Loot` `&"drum"` entries exist (`Loot.deal(g)` contains zero `&"drum"` items).
   - All 4 `Landmarks` scenes load as `RigidBody3D` `ToyProp`s with root `CollisionShape3D`, Layer-5 `SiphonArea`, `max_scoops < 0` (unlimited scoops), and valid proxy mode (`freeze == true`, `collision_layer == 0`).
   - All `Landmarks.deal(g)` positions satisfy dry/flat/headroom/chest spacing, `>= 4.0 m` from every `ToyProps` entry, and `>= 10.0 m` between any `fuel_drum` and any fire/electric toy or landmark.
2. **Live-World Zero-Self-Ignition Soak Check:**
   - Spin up a headless `CityWorld` on a real seed, spawn the Anchor Island's `CampfireToy` + scatter toys (and a Ship's `ShipBoilerToy` + `FuelDrumToy`), step physics & voxel chemistry for `~4–5 s` of simulated time with zero player input, and assert:
     - **Zero burning voxels** (`world.get_burning_points(...)` is empty).
     - **Zero explosions** (`world.exploded` never fires, all `FuelDrumToy`s remain intact and non-fusing).
     - **Zero unintended depletion** of any spawned toy.
   - Verify positive intentional reactions still work: moving a `BlazingBrazier` or `CampfireToy` next to a `FuelDrumToy` (or shooting it with water/fire) still triggers its fuse / Steam Geyser cleanly!

---

## 6. What's Left to the Builder

- **GLB Scale, Orientation & Collider Fitting:** Inspect each of the 4 imported `.glb` meshes' native bounding boxes in Godot (especially `ice_piece.glb` and `boiler_firetube.glb`) to scale `Visual` cleanly to human-carryable proportions (`~0.8–1.3 m` for `CampfireToy`, `IceCoreToy`, `HeavyBatteryToy`; chunky `~1.1–1.5 m` for `ShipBoilerToy`), fit each root `CollisionShape3D`, tune custom low `center_of_mass`, and verify `carry_offset` so none clip into the camera when carried.
- **Asset Texture Packaging:** Check whether `Campfire_StoneRing_Burning.glb`, `Campfire_StoneRing_Unlit.glb`, and `boiler_firetube.glb` embed their textures or reference sibling texture folders, and copy only the needed texture files into `game/world/toys/assets/` so Godot imports with zero broken paths.
- **VFX & Lighting Polish per Landmark Toy:** Author clean `Vfx` particle nodes and subtle `OmniLight3D`s matching the existing 5 toys (cozy campfire embers + warm light, furnace firebox glow + heavy sparks on `ShipBoilerToy`, crisp icy mist on `IceCoreToy`, electric crackle on `HeavyBatteryToy`).
- **PoiAtmosphere Follow/Pause Hook:** Wire live `Landmarks` `ToyProp` instances into `PoiAtmosphere` (if straightforward) so smoke plumes follow a carried `CampfireToy`/`ShipBoilerToy` and pause if extinguished or drowned.
- **Cracked-Ice Texture Tuning:** Convert the 4 `ice_crack` `.tga` maps to `.png` under `game/materials/textures/ice_crack/` (resizing to `1024×1024` or matching existing `game/materials/textures/ice/` resolution) and verify `Mat.ICE` looks crisp under the cel shader on both `SeaIce` floes and `ICE_MONOLITH`.
- **Design Docs Sync:** Update `docs/design-docs/flooded_city_tower_gdd.md`, `docs/design-docs/archipelago-and-pois.md`, and `docs/design-docs/elements-and-materials.md` to document the 9 uniform carryable `ToyProp`s, floating `IceCoreToy` sea-ice floes, and removal of voxel-stamping landmarks and legacy voxel drums.
