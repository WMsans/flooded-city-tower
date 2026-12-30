# Multiplicative Toybox, Readable Local Ingredients & Distinct POI Challenges

**Date:** 2026-12-30  
**Status:** Approved  
**Parent GDD:** [flooded_city_tower_gdd.md](../../design-docs/flooded_city_tower_gdd.md)  
**Related Docs:** [elements-and-materials.md](../../design-docs/elements-and-materials.md), [archipelago-and-pois.md](../../design-docs/archipelago-and-pois.md), [2026-12-28-relic-chests-and-locator-design.md](2026-12-28-relic-chests-and-locator-design.md), [2026-12-28-climbing-rework-design.md](2026-12-28-climbing-rework-design.md)

---

## 1. Intent & The Why

Playtesting revealed two interlocking problems with exploration and treasure hunting:

1. **Nobody discovers or uses elemental reactions—everyone climbs, Minecraft-pillars, or gives up.** Even though `Geyser`, `Blast`, `ChargedRubber`, `Magnet`, and `SeaIce` exist in the codebase, players never reach for them when looking at a tower because:
   - Terrain and open-water **Steam Geyser** triggers aren't wired up (`Geyser.erupt` is only called on burning player bodies in `chem_body.gd`), and `Landmark` strips `fire_strength` from boilers and embers, hiding flames and breaking oil ignition.
   - Carrying and firing a deliberate two-step combo from a single random-draw `Tank` fights whatever building stock the player already holds.
   - Two seconds of siphoning dirt gives ~33 small `0.75 m` spheres—each shorter than the player's `1.69 m` jump height—letting players mindlessly jump-pillar ~35 m up any wall faster and cheaper than attempting any reaction.
   - Elemental ingredients (`Oil`, `Rubber`, `Fire`, `Frost`, `Charge`) are scarce, visually quiet, and isolated to distant POI types, so standing under a typical ruin gives players zero readable toys to combine.
2. **Every POI poses the same "climb to get chest" challenge.** `CityTerrain::place_chests()` runs one uniform formula across all six POI archetypes (apex roof, `2.5 m` pedestal, flat-ground bump). Climbing or pillaring solves every single one.

**Goal:** Deliver true *Breath of the Wild* multiplicative gameplay—where seeing *any* landmark sparks 3–5 creative solutions on sight—and give each of the six POI archetypes a distinct, pure-systemic *BotW* / *Donkey Kong Bananza* challenge built strictly out of voxels, chemistry, and gravity.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **LIFO (Last-In, First-Out) Siphon-Sprayer:** Keep zero-mode controls (no new buttons, wheels, or menus), but spray the most recently siphoned material/element layer first—shown clearly at the active tip of `StorageBar`—so quick two-step combos (*siphon water → shoot boiler*, *siphon oil → shoot spark*) work reliably on the first try.
- **Chunkier building & digging, tighter base tank, snappy elemental splashes:** Raise base solid sprayed block size so one boulder is physically taller than the player's `~1.69 m` jump height (stopping mindless 1×1 underfoot jump-pillaring naturally via capsule overlap), increase base siphon dig radius proportionally for satisfying *DK Bananza*-style tunneling, tighten base tank capacity so building stock is a real tactical choice, and fire live elemental shots (`Water`, `Oil`, burning/frosted/charged payloads) as compact, cheap chemistry splashes (`3–4 units` each) that never enable pillaring.
- **Working, unmistakable chemistry reactions:** Wire up terrain and open-sea Steam Geysers, restore persistent live flames on boilers/embers/braziers, and ensure 1–2 quick combo shots reliably trigger Wet+Frost concrete cracking and Glass thermal shock.
- **Five iconic, readable local ingredients ("BotW Toy Props"):** Scatter 5 unmistakable, high-contrast elemental props—**Blazing Brazier**, **Red Fuel Drum & Oil Pool**, **Striped Rubber Bumper**, **Leaking Cryo Tank**, and **Sparking Junction Box**—in intentional **combo sightlines** right beside obstacles across *all* POIs (while keeping bulk stockpiles localized to signature POIs), with a clean prop-siphon path that yields usable Day-1 charges without vaporizing the terrain behind them.
- **Six distinct pure-systemic POI challenges:** Redesign each POI archetype in `city_terrain.cpp` to host its own physical/chemical voxel set-piece (rigged timber drop or sea-cave vein on Islands; sealed masonry/glass vault or skybridge chasm on Ruins; blazing boiler steam shaft + hatched cargo hold on Freighters; glacial ice-encased chest + interior snow-vein tunnel on Seawalls; launch chasm + sub-deck glass-skylight vault on Floating Islands; electrified cage + magnetic heist on the Beacon Spire), plus a Day-1 self-demonstrating showcase on the Anchor Island.

### Non-Goals
- No enemies, combat, weapons, or separate handheld tools.
- No modular contraptions, switches, pressure plates, ropes, pistons, or bespoke puzzle scripts—every challenge is pure systemic voxel geometry + chemistry + gravity.
- No material-picker UI, scroll-wheel mode switching, or tutorial popups/recipe screens.
- No audio system additions (visual/physical feedback only, consistent with existing specs).
- No tests or `tests/` directory (strictly forbidden by `AGENTS.md`).

### Anti-Goals (Failure Modes to Prevent)
- **Random scatter noise:** Placing elemental props randomly around a POI where they don't pair spatially with an obstacle or sightline, or placing a Fuel Drum with no ignition source nearby.
- **Floating visual trim or 20-second self-burnout:** Leaving decorative meshes floating after destruction, or letting Braziers/Boilers burn their own `Mat.CHAR` to air 20 s after entering chemistry range.
- **Unbreachable soft-locks:** Creating a sealed vault, ice monolith, or electric cage without at least 3 distinct systemic ways to crack it (and local Day-1-usable ingredients staged nearby).
- **Breaking late-game tower building or rafting:** Curbing 1×1 underfoot jump-pillaring must never break grounded staircase/bridge/shelter construction, Dawn-1 sea-water raft propulsion, or `Deep Tank` / `Heavy Shot` / `Mix Catalyst` / `Alchemist's Press` relic scaling.
- **40 m terrain pop-in:** Carving hollow vaults, ice blocks, or glass skylights at runtime inside `Loot.NEAR` instead of baking them into the analytic C++ SDF.
- **Crowded visible chests:** Violating `VISIBLE_MIN_SPACING = 14.0 m` or leaking buried-mound chests through far LOD terrain.

---

## 3. Constraints

- **Engine & Physics:** Godot `4.8` (`Forward Plus`, `Jolt Physics`), `dk_voxel` GDExtension (`tools/build.sh` rebuilds C++). Player capsule: radius `0.35 m`, height `1.8 m`, `Player.JUMP = 9.0`, `Player.GRAVITY = 24.0` (jump apex = `1.6875 m`).
- **Cel Pipeline (`cel_effect.gd`, `leaf_seed.glsl`):** All opaque prop meshes/materials must use `roughness <= 0.85`, `metallic = 0.0`, `specular_mode = SPECULAR_DISABLED` so they inherit `CelEffect` bands cleanly and never trigger `leaf_seed.glsl`'s `roughness > 0.91` foliage mask.
- **Collision Layers:** Layer `1` = terrain/fragments, Layer `2` = player, Layer `3` (bit `4`) = debris, Layer `4` (bit `8`) = chest solid body. `ToyProp` visual trim meshes are non-colliding; each `ToyProp` exposes a lightweight `Area3D` siphon target on **dedicated Layer `5` (bit `16`)** *(my call)* queried exclusively by `SiphonSprayer.siphon_once()` so it never blocks player movement, climbing, sprayed shots, or voxel physics.
- **Relic Compatibility (`game/relics/*`, `game/debug/creative.gd`):** Existing relics read `tank.held.size()` (`MixCatalyst`), `tank.amount_of(m)` / `tank.state_of(m)` / `tank.take(m, n)` / `tank.fill(...)` (`AlchemistPress`, `SalvoPump`, `ThermalSiphon`), and `creative.gd` clears and fills the tank. The LIFO `Tank` must preserve these public APIs cleanly.
- **Streaming Boundary (`Loot.NEAR = 40.0 m`):** Live voxel props, landmarks, and chests spawn inside `40 m` once collision is ready. Key visual props need lightweight distant proxies (fading cleanly out to `~85 m`) so players read a POI's combo toys from their raft as they approach.
- **No Tests (`AGENTS.md`):** Do not add, restore, or run tests or add a `tests/` directory. Keep `addons/dk_voxel/src/selftest.cpp` compiling with `tools/build.sh` if any C++ signatures or chemistry constants change.

---

## 4. Approaches Considered

1. **Approach 1 — Hybrid C++ POI Set-Pieces + GDScript Toy-Prop Director & LIFO Sprayer *(Selected)*:**
   - Implement the LIFO tank, larger block/dig scale, smaller base tank, cheap compact elemental splashes, Steam Geyser triggers, and `ToyProps` director (5 high-contrast voxel+visual elemental props with combo sightlines & dedicated prop-siphon) in GDScript; bake the 6 distinct POI structures (hollow caves/vaults, ice monolith, glass skylights, timber rigging, electrified cage) and structured `CityChallengeAnchor` records into C++ `city_terrain.cpp` (plus minor C++ chemistry tuning in `25_frost.cpp` so 1–2 quick Wet+Frost shots reliably crack Concrete).
   - *Trade-off:* Requires rebuilding `dk_voxel`, but guarantees pop-in-free hollow chambers and veins at every LOD while keeping prop readability, particles, and combo-pairing fast to iterate on in GDScript.
2. **Approach 2 — GDScript-Only Runtime Stamping (Zero C++ Changes):**
   - Carve vaults/tunnels/ice blocks at runtime via `world.dig_box`/`build_box` inside `40 m` and relocate chests in `pickups.gd`.
   - *Trade-off:* Zero C++ compile step, but causes jarring `40 m` terrain morph/pop-in, breaks distant chest proxy alignment, and collides unpredictably with tilted procedural buildings.
3. **Approach 3 — Everything Baked in C++ (`city_terrain.cpp` owns both chambers and props):**
   - Put both POI set-piece chambers and all local elemental props directly into `CityPOI::props` in C++, using GDScript only for live stamps/VFX.
   - *Trade-off:* Props show at far LODs, but raw voxel props without crisp color/silhouette trim blend into city rubble from afar, and tuning combo placements requires C++ rebuilds.

**Why Approach 1:** C++ SDF owns structural geometry that must be solid/hollow at all LODs with zero pop-in, while GDScript owns tactile sprayer feel, chemistry reactions, and visually unmistakable *BotW*-style local props.

---

## 5. Detailed Design

### 5.1 LIFO Tank, Larger Building/Digging, Tighter Tank & Elemental Splashes

#### 5.1.1 Run-Length LIFO Stack (`game/player/tank.gd`)
Replace unordered random material drawing with an ordered **run-length LIFO stack** (`layers: Array[Dictionary]`, each `{ "material": int, "amount": int, "state": Dictionary }`, index `0` = oldest bottom, index `-1` = newest active nozzle tip):

- **`fill(m, s, n)`:**
  - Caps `taken = mini(n, capacity)`.
  - If `total() + taken > capacity`, trims the overflow from the **oldest bottom layers (`layers[0]`, `layers[1]`, ...)** first—never displacing the fresh scoop.
  - If `layers` is non-empty and `layers[-1].material == m`, merges into the top layer (summing `amount` and blending `state` fields weighted by `old_amt` vs `taken`).
  - Otherwise appends a new top layer `{ "material": m, "amount": taken, "state": copied_state }`.
  - Synchronizes the legacy summary dictionary `held` (`{ mat: { "amount": sum, "state": top_or_blended_state } }`) after every mutation so `MixCatalyst`, `ThermalSiphon`, `SalvoPump`, and `AlchemistPress` continue working seamlessly.
- **`draw(_rng)` (LIFO pop):**
  - Always draws 1 unit from the **top layer (`layers[-1]`)**—zero RNG.
  - Decrements `layers[-1].amount`; pops the layer when it hits `0`, immediately exposing the next layer underneath.
  - Preserves the `_rng` parameter signature so callers don't break.
- **`take(m, n)` and `take_any(n, first, _rng)`:**
  - `take(m, n)` consumes units of `m` from the **topmost matching layer(s) downward** (keeping `held` synced).
  - `take_any(n, first, _rng)` pays from `first` (topmost downward), then consumes any remaining shortfall from the current top layer (`layers[-1]`) downward.
- **`clear()` and `top_layer()` helpers:**
  - Add `func clear() -> void` (clearing `layers`, `held`, and `carry`) and update `game/debug/creative.gd:171` to call `tank.clear()` instead of `tank.held.clear()`.
  - Add `func top_layer() -> Dictionary` and `func stack_layers() -> Array[Dictionary]` for the HUD.
- **Aim-priority terrain dig ordering (`_store_dig` in `siphon_sprayer.gd`) *(my call)*:**
  - When a `1.50 m` terrain dig carves multiple materials in one pulse, sort the `removed` material keys so the directly aimed surface material (from `terrain.material`) is pushed **last** (landing on top of the LIFO stack!).

#### 5.1.2 Bigger Building Blocks, Bigger Digging, Tighter Tank & Compact Elemental Splashes (`siphon_sprayer.gd`, `shot.gd`)
*(User-decided: larger solid blocks > jump height, larger dig radius, smaller base tank, and compact cheap elemental splashes that stamp chemistry without enabling pillaring.)*

| Constant / Rule | Current | New | Behavior & Rationale |
|---|---:|---:|---|
| `Tank.BASE_CAPACITY` | `100` units | **`80` units** | Holds **5** full-size solid building boulders at base (down from 33 pebbles), turning building stock into a real tactical resource while `Deep Tank` still scales into massive late-game towers. |
| **Solid Building Shot (`BASE_SHOT_RADIUS` / `Shot.radius`)** | `0.75 m` (`3` units, `0.08 s` cd) | **`1.25 m`** (`2.5 m` Ø, **`16` units**, **`0.18 s`** cd) | Applies to plain structural solids (`Foam`, `Timber`, `Rubber`, `Concrete`, `Brick`, `Steel`, `Rusted Steel`, `Glass`, `Ice`, `Permafrost`, `Rock`, plain `Rubble`/`Sand`/`Snow`). Placed at `hit + normal * (r * 0.5)`, top rises `1.875 m > 1.6875 m` jump apex; looking down mid-jump places `build_at` `1.41 m` from capsule bottom (`<= 0.35 + 1.25 = 1.60 m`), so `_overlaps_player_capsule` **physically blocks 1×1 underfoot jump-pillaring** with zero artificial locks while grounded building feels bold and chunky. **`Mat.RUBBER` always fires as a real solid bounce boulder** (touching it bounces you rather than pillaring). |
| **Compact Elemental Splash Shot** *(User-decided 1A)* | Same as solid (`16` units) | **Splash mode** (`splash = true` on `Shot`): visual glob radius **`0.65 m`**, **`cost = 3` units** (`2` for `Mat.WATER`), **`cooldown = 0.10 s`** | Triggers automatically in `make_shot()` when `material == Mat.WATER`, `material == Mat.FUEL`, OR when a non-rubber soft carrier (`Char`, `Snow`, `Rubble`, `Sand`, `Sludge`, `Overgrowth`, `Foliage`) carries a **live elemental state** (`fire_strength >= 0.3`, `temperature >= 200°C`, `frost >= 0.4`, `charge >= 0.3`, or `oil >= 0.3`). **Does NOT stamp a solid voxel sphere into terrain** (cannot be jump-pillared!)—instead stamps a wide chemistry splash (`radius = 1.35 m`, `STAMP_LIFETIME = 1.4 s`), triggers `Geyser`/`Blast`/`SeaIce`/`ChargedRubber`/`FloodHazards`, and pushes loose bodies/rafts. One `~16`-unit elemental scoop from a Toy Prop gives **4–5 crisp combo shots**! *(Solid structural materials carrying a state—like hot/charged `Steel` or `Concrete`—still build solid `1.25 m` boulders carrying their state so forging/magnet-block construction stays intact.)* |
| `SiphonSprayer.BASE_DIG_RADIUS` | `1.00 m` (`2.0 m` Ø) | **`1.50 m`** (`3.0 m` Ø) | Punches walkable `3.0 m`-wide *DK Bananza* tunnels in 1–2 pulses (~`27` units per pulse = ~1.7 solid boulders). |
| **`water_units()` per siphon pulse** *(my call)* | Full sphere volume (`~27` units) | **Capped to `12` units × `dig_yield()`** | One quick tap on open water loads a clean ~15% Sea Water cap onto the LIFO tip (6 water shots!) without wiping out carried building stock. |
| **Soft Caps (`DIG_CAP`, `SHOT_CAP`)** | `5.5 m`, `3.5 m` | Keep `5.5 m`, `3.5 m` | Preserves full relic scaling headroom (`Heavy Shot`, `Mortar`, `Overpressure`, `Wide Bore`). |

#### 5.1.3 StorageBar LIFO Readability (`hud.gd`, `bar.gd`, `bar_overlay_layer.gd`)
- Render `StorageBar` segments **in true LIFO stack order from left (oldest bottom) to right (newest active nozzle tip)** instead of sorting by largest amount.
- Give each stack layer a unique segment id (`"layer_%d_%d" % [i, mat]`) so adjacent layers keep clean dividers.
- Highlight the **rightmost (active next-to-fire) layer** in `BarOverlayLayer` with a crisp PEAK-styled cream nozzle-tip bracket/cap (`UiTheme.CREAM`, `2–3 px` accent on the active right edge of the fill) so players always know at a glance *exactly* what will spray next—with zero text or numbers added.
- In `ChemRow`, show badges at full opacity (`1.0`) for elements present on the **top active layer**, and at muted opacity (`0.40`) for elements carried deeper in the stack *(my call)*.

---

### 5.2 Working, Unmistakable Chemistry Triggers & Live Landmarks

#### 5.2.1 Wire Missing Terrain & Open-Sea Steam Geysers (`siphon_sprayer.gd`, `geyser.gd`)
Add deterministic world triggers with a per-spot cooldown (`0.8 s` within `2.5 m`, tracked in `Geyser`) so holding spray yields rhythmic, controllable plumes:

1. **Water/Wet shot hitting Hot/Burning Terrain or Fragment (`SiphonSprayer._impact`):**
   - Sample `target_chem` at `hit.position - hit.normal * 0.25` (from `city.world.get_chemistry` or `frag.get_chemistry`) before stamping.
   - If the incoming shot is wet (`mat == Mat.WATER` or `wetness >= 0.5`) AND (`target_chem.temperature >= 200.0` or `target_chem.fire_strength >= 0.3`):
     - Call `Geyser.erupt(city, hit.position, 1.0)` and douse/cool the immediate impact spot (`temperature: 100.0, wetness: 1.0, fire_strength: 0.0`). Persistent `Landmark` / `Brazier` cores re-stamp on their next tick, enabling clean repeat launches!
2. **Fire/Hot shot hitting Wet Terrain, Fragment, or Open Sea (`SiphonSprayer._impact` & `_flood_impact`):**
   - If the incoming shot carries live heat/fire (`fire_strength >= 0.3` or `temperature >= 200.0`) and is **not** oiled (`mat != Mat.FUEL` and `oil < 0.2`):
     - On **open sea** (`_flood_impact`): call `Geyser.erupt(city, point, 1.0)` (unless detonating an overlapping oil slick at `point`—oil blast takes priority!).
     - On **soaked terrain/fragment** (`target_chem.wetness >= 0.5` or hit material == `Mat.WATER`): call `Geyser.erupt(city, hit.position, 1.0)`.

#### 5.2.2 1–2 Shot Chemistry Reliability (`siphon_sprayer.gd`, `25_frost.cpp`) *(my call)*
- **Glass Thermal Shock fix (`siphon_sprayer.gd:_element_values`):** Always include `"temperature"` when `mat == Mat.WATER` (even at ambient `20°C`!) instead of skipping values within `0.5°C` of ambient—so splashing Sea Water onto heated Glass (`>= 270°C`) drops its temperature by `>= 250°C` in one tick and shatters it cleanly in `26_thermal_shock.cpp`!
- **Wet + Frost Concrete Cracking responsiveness (`siphon_sprayer.gd` & `25_frost.cpp`):**
  - Raise `SiphonSprayer.STAMP_LIFETIME` from `0.5 s → 1.4 s` (for elemental splashes, `radius = 1.35 m`), and ensure deep-frosted shots from Cryo Tanks / Cryo-Vaults carry `temperature = -40°C, frost = 1.0`.
  - In `addons/dk_voxel/src/core/chemistry/rules/25_frost.cpp`, increase the wet-surface frost growth multiplier (or lower the wet-masonry frost-crack threshold slightly) so **1 Water splash + 1–2 Frost splashes** reliably crack `Concrete`/`Brick`/`Stone` → `Rubble` within `~1.0 s` (updating `selftest.cpp` if any timing assertions tighten).

#### 5.2.3 Persistent Visible Flames & Re-Anchored Landmarks (`landmark.gd`, `landmarks.gd`) *(my call)*
- **Never burn out to air after 20 s (`landmark.gd`):** Because `Mat.CHAR` burns to air in `20 s` and `VoxelFlames` + `get_chemistry()` require `F_burn > 0`, give every `boiler` and `embers` `Landmark` a permanent `0.7 m` `Mat.FOUNDATION` core ringed by a `Mat.CHAR` ember collar that **replenishes every `8.0 s`** while `alive == true` (still stops permanently once `city.flood.level > global_position.y + CORE`). Stamp wide `temperature` (`2.0 m`) + tight `fire_strength` (`1.0 m`, `1.0` on boilers, `0.7` on embers) so `VoxelFlames` visibly roars AND siphoning near the core always loads real `fire_strength` onto the player's LIFO tip without setting whole islands on fire.
- **Re-anchor Ship Boilers & Retire Duplicate Fuel (`landmarks.gd`, `landmark.gd`):**
  - Have `Landmarks.deal()` place each Ship's `boiler` at its `STEAM_SHAFT` challenge anchor (falling back to `_stand()` if absent) so the blazing boiler always sits cleanly underneath the overhanging mast/wheelhouse chest!
  - Keep the Beacon Spire's `mast` at the upper crown/apex; `ELECTRIC_CAGE` runs its own local live charge emitter (`§5.4.2`).
  - Remove `Landmark._lay_fuel()` so `ToyProps` cleanly owns all trimmed **Red Fuel Drums & Oil Pools** on Ships without creating duplicate untrimmed drums.

---

### 5.3 Five Readable Local Elemental Toy Props ("BotW Combo Ingredients")

**New Files:**
- Spawner / director: `game/world/toy_props.gd` (`class_name ToyProps extends Loot`), wired into `CityWorld` alongside `Landmarks` and `Pickups`.
- Shared abstract base: `game/world/toys/toy_prop.gd` (`class_name ToyProp extends Node3D`) — owns shared siphon scoop budget, Layer `5` (`bit 16`) `SiphonArea` hook, blast/flood/voxel-removal cleanup, and proxy-mode toggle.
- Five dedicated scenes + subclasses *(User-decided: separate authored Godot `.tscn` scenes and classes—never runtime-generated node trees—so human editors can open, restyle, or swap meshes/materials/particles directly in the Godot Editor)*:
  1. `game/world/toys/blazing_brazier.tscn` + `game/world/toys/blazing_brazier.gd` (`class_name BlazingBrazier extends ToyProp`)
  2. `game/world/toys/fuel_drum_toy.tscn` + `game/world/toys/fuel_drum_toy.gd` (`class_name FuelDrumToy extends ToyProp`)
  3. `game/world/toys/rubber_bumper_toy.tscn` + `game/world/toys/rubber_bumper_toy.gd` (`class_name RubberBumperToy extends ToyProp`)
  4. `game/world/toys/cryo_tank_toy.tscn` + `game/world/toys/cryo_tank_toy.gd` (`class_name CryoTankToy extends ToyProp`)
  5. `game/world/toys/spark_box_toy.tscn` + `game/world/toys/spark_box_toy.gd` (`class_name SparkBoxToy extends ToyProp`)

Each `.tscn` scene directly instances real imported low-poly 3D models copied into `game/world/toys/assets/` from `/home/jeremy/Pictures/slops/low poly/Dungeon_Kit` and `/home/jeremy/Pictures/slops/low poly/barel` (zero primitive `BoxMesh`/`CylinderMesh`/`SphereMesh` models!), preserving cel-compatible shading (`roughness <= 0.85`, `metallic = 0.0`, `specular_mode = SPECULAR_DISABLED`), alongside authored ambient `GPUParticles3D` cues and `SiphonArea` (`Area3D` + `CollisionShape3D`, `collision_layer = 16`, `collision_mask = 0`) as editable scene nodes. `ToyProps` preloads these 5 `PackedScene`s and instantiates them both for live props (`<= 40 m`) and for lightweight distant silhouette proxies (`~85 m`, instantiated with `proxy_mode = true` so `SiphonArea`, voxel stamping, physics ticks, and heavy particles stay off while editor visual changes apply everywhere automatically).

Bulk stockpiles stay localized to signature POIs, while these 5 unmistakable, high-contrast local props are staged in **intentional combo sightlines** right beside obstacles across *all* POIs.

#### 5.3.1 Dedicated Toy-Prop Siphon Path *(User-decided 1A)*
Each live `ToyProp` scene carries an authored `SiphonArea` (`Area3D` + `SphereShape3D` radius `0.85–1.05 m`) on **Layer `5` (bit `16`)** (`collision_layer = 16, collision_mask = 0`, never blocking movement, climbing, or shots).
- In `SiphonSprayer.siphon_once()`, before carving static terrain, cast a short ray against Layer `16` (`collide_with_areas = true`, occluded by any closer Layer `1` terrain hit).
- When aiming at a live `ToyProp`:
  - **Works at Hardness 1** for all 5 prop classes (even `FuelDrumToy` Oil and `RubberBumperToy` Rubber!)—zero `Intake` lock on local Day-1 combo toys!
  - Calls `prop.siphon_scoop()` which returns `{ "material": int, "state": Dictionary, "amount": int }` (`16` units) deposited straight onto the **top of the LIFO tank** (giving 4–5 elemental splash shots, or 1 portable `Rubber` bounce boulder!) **without** carving 20 units of dirt behind the prop!
  - Each `ToyProp` subclass configures its own `@export var max_scoops` (`3` by default; `2` on `RubberBumperToy` so Rubber stays tactical) and depletes cleanly once spent (removing its stamped voxel core and freeing itself).
  - Players can *still* trigger any prop in place directly by shooting/splashing/igniting/jumping on its real `dk_voxel` voxels!

#### 5.3.2 The Five Iconic Toy Classes & Scenes

Every toy class stamps **real voxels + live chemistry** into `city.world` in `_stamp_world()` and renders via its authored `.tscn` visual nodes readable from `50 m+` away:

| Class & Scene (`kind`) | Real Voxel Core & Persistence | Imported 3D Model & Authored Scene VFX | Direct World Interaction & Prop-Siphon Payload (`16` units) |
|---|---|---|---|
| **`BlazingBrazier`** (`blazing_brazier.tscn`, `&"brazier"`) | `0.55 m` `Mat.FOUNDATION` bowl + `0.65 m` `Mat.CHAR` coal bed replenished every `8 s` while alive *(my call)*; stamps `temperature = 700°C, fire_strength = 0.9` (`1.0 m`). | Imported `brazier_standing.glb` (`Dungeon_Kit` — iron tripod brazier with stylized low-poly flame spires) + roaring `VoxelFlames` + authored ember `GPUParticles3D`. | Splash Water on it → **instant 14 m Steam Geyser** right where it stands! Siphon (`3` scoops) → `Mat.CHAR` (`temperature: 700, fire_strength: 0.95`) — 5 fiery splashes! |
| **`FuelDrumToy`** (`fuel_drum_toy.tscn`, `&"fuel_drum"`) | `0.48 m × 0.85 m` `Mat.FUEL` voxel cylinder + `1.1 m` surface `oil = 1.0` pool stamp. | Imported `barel.fbx` (`barel/` — low-poly fuel barrel; `GasCan.fbx` also copied into `assets/` for optional editor swap) + authored oil shimmer `GPUParticles3D`. | Hit with Fire (`0.4 s` hiss/flare) or Charge Spark (instant) → **4.0–5.5 m Blast** (cracks H3–H4 walls/ice/glass, launches `18–22 m`!). Siphon (`3` scoops) → `Mat.FUEL` (`oil: 1.0`) — 5 oil splashes / sea slicks! |
| **`RubberBumperToy`** (`rubber_bumper_toy.tscn`, `&"rubber_pad"`) | `1.35 × 0.55 × 1.35 m` `Mat.RUBBER` voxel pad (flat for vertical bounce, or **tilted `28–35°`** along `approach` for chasm launches!). | Imported `pressure_plate.glb` (`Dungeon_Kit` — beveled square launch plate with glowing cyan target emblem) + authored `ChargedSparks` `GPUParticles3D` when energized! | Jump on it → **`7 m` bounce** (0 fall dmg). Hit with Charge → **`16 m` directional catapult** along pad normal! Siphon (`2` scoops) → `Mat.RUBBER` (portable `1.25 m` bounce boulder!). |
| **`CryoTankToy`** (`cryo_tank_toy.tscn`, `&"cryo_tank"`) | `0.75 m` `Mat.SNOW` + `Mat.ICE` frosted core stamping `frost = 1.0, temperature = -40°C` (`1.2 m`). | Imported `crystal_pillar.glb` (`Dungeon_Kit` — pale icy-blue crystal pillar in metal cradle with floating ice rings) + authored cold mist `GPUParticles3D`. | Siphon (`3` scoops) → `Mat.SNOW` (`frost: 1.0, temperature: -40.0`) — 5 frost splashes (instant **Sea-Ice stepping-stones**, **Wet+Frost concrete cracking**, breaking wet shock circuits!). |
| **`SparkBoxToy`** (`spark_box_toy.tscn`, `&"spark_box"`) | `0.70 m` conductive `Mat.STEEL` core stamping `charge = 1.0` (`1.2 m`) every `0.6 s`. | Imported `6v_battery.glb` (copied from `barel/6v Batteries by Jarlan Perez - 6lL1xaadlw0.glb` — chunky 6V battery) + authored intermittent blue-white electric arc `GPUParticles3D`. | Siphon (`3` scoops) → `Mat.RUBBLE` (`charge: 1.0`) — 5 charge splashes (instant rainproof Oil detonation, super-charging Rubber pads to `16 m`, magnetizing Steel!). Spraying Rubber/Steel next to it also energizes in place! |

#### 5.3.3 Combo Sightline Staging & Self-Cleaning Lifecycle (`toy_props.gd`, `toy_prop.gd`)
- **Guaranteed Complete Combo Pairs at Every Challenge Anchor** *(no unignitable lone Fuel Drums — my call)*:
  - `SHOWCASE_BAY` (Anchor Island Dawn 1): **Blazing Brazier** right at the water's edge + **Striped Rubber Bumper** angled toward the upper plaza + **Red Fuel Drum** nestled directly against a cracked concrete block within `5 m` of the Brazier!
  - `CRANE` (Island rigged chest): **Blazing Brazier** (burn timber stilts *or* splash for Steam Geyser) + **Striped Rubber Bumper** (angled toward crane top).
  - `SEA_CAVE` (Island soft vein): **Red Fuel Drum** + **Sparking Junction Box** (blast entry fast, or simply carve in with the `1.5 m` dig bore).
  - `VAULT` (Ruin sealed masonry/glass chamber): **Red Fuel Drum** (`<= 4.5 m` from breach wall) + **Sparking Junction Box** (instant ignition for blast!) + **Leaking Cryo Tank** (within `7 m` for Wet+Frost crack alternative).
  - `CHASM` (Ruin / Floating Island gap lip): **Striped Rubber Bumper** (tilted `30°` across gap) + **Sparking Junction Box** right beside it (`7 m → 16 m` catapult!).
  - `STEAM_SHAFT` (Ship boiler): Boiler sits at anchor; **Striped Rubber Bumper** on hull flank.
  - `CARGO_HOLD` (Ship hatched hold): **Red Fuel Drum** + oil pool right on the hatch edge (paired with the Ship's blazing Boiler / nearby **Sparking Junction Box**).
  - `ICE_LOCK` (Seawall frozen chest): **Blazing Brazier** (within `8–12 m` on nearby parapet/ledge to melt ice) + **Red Fuel Drum** (blast shatter).
  - `WALL_TUNNEL` (Seawall glass bay → interior snow vein): **Blazing Brazier** + **Red Fuel Drum** + **Leaking Cryo Tank** near the bay base (blast, thermal-shock glass, or freeze-crack concrete).
  - `SKYLIGHT_VAULT` (Floating Island glass floor): **Red Fuel Drum** + **Blazing Brazier** + **Sparking Junction Box** on the highway deck (blast *or* thermal-shock the glass floor).
  - `ELECTRIC_CAGE` (Spire live cage): **Striped Rubber Bumper** (within `6 m` outside cage—insulate & catapult) + **Leaking Cryo Tank** (break wet circuits) + **2 loose `TerrainDebris` / fragment `Mat.STEEL` chunks** *(my call)* outside the cage so Day 1–3 players without `Intake 4–5` can siphon/charge steel for the **Magnetic Heist**!
- **General Approach Toys (1–2 per POI base/mid):** Every Island, Ruin Cluster, Ship, and Seawall also gets 1–2 approach-level toys near its main landing/tower face (e.g., waterline **Brazier** or angled **Rubber Bumper**) so approaching *any* tower offers immediate multiplicative routes.
- **Distant Silhouette Proxies (`~85 m`):** `ToyProps` spawns lightweight static visual proxies for planned props (freed when the live `ToyProp` spawns at `40 m` or when drowned) so players read red drums, yellow bounce pads, flames, and sparks from their raft.
- **Clean Destruction Lifecycle (`ToyProp`):**
  - Destroys/cleans up immediately when: (a) `scoops_left <= 0` (depleted by prop-siphoning, also clears its stamped core voxels), (b) `city.world.exploded` fires within `radius + 1.5 m`, (c) `city.flood.level > global_position.y + 0.5`, or (d) for non-replenishing props (`fuel_drum`, `rubber_pad`, `cryo_tank`, `spark_box`), its core voxel `density < 0.5` at `2 Hz` polling.
  - Because Braziers replenish their `Mat.CHAR` coals every `8 s` while `scoops_left > 0`, they never falsely self-despawn from natural burn-out—and still vanish cleanly when siphoned empty, blasted, or drowned!

---

### 5.4 Six Distinct Systemic POI Challenges & C++ SDF Anchors

**Files:** `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}`, `addons/dk_voxel/src/terrain/terrain_resources.{h,cpp}`, `game/world/pickups.gd`, `game/world/pickup.gd`, `game/behaviours/magnet.gd`.

#### 5.4.1 Structured Challenge Anchor Record (`CityChallengeAnchor`)
Add to `city_terrain.h`:
```cpp
struct CityChallengeAnchor {
    enum Kind : uint8_t {
        CRANE,          // Island: high rigged timber platform (burn/undermine to drop, or bounce up)
        SEA_CAVE,       // Island: cliffside hollow pocket plugged by soft sand/rubble vein
        VAULT,          // Ruin Cluster: hollow chamber behind breachable concrete/brick + glass slit
        CHASM,          // Ruin Cluster / Floating Island: elevated gap launch lip
        STEAM_SHAFT,    // Ship: blazing boiler updraft below high mast/wheelhouse
        CARGO_HOLD,     // Ship: recessed midship hold capped by blastable/burnable hatch
        ICE_LOCK,       // Seawall: chest frozen inside solid CITY_ICE monolith
        WALL_TUNNEL,    // Seawall: recessed glass bay opening into rising interior snow/rubble vein
        SKYLIGHT_VAULT, // Floating Island: hollow sub-deck belly under CITY_GLASS skylight floor
        ELECTRIC_CAGE,  // Spire: barred live-charged enclosure on upper collar deck
        SHOWCASE_BAY,   // Anchor Island: Dawn-1 shoreline trio (brazier-at-water + rubber + drum+wall)
    };
    Vec3 pos{0, 0, 0};      // world center of obstacle / chest target
    Vec3 approach{0, 0, 0}; // world direction pointing outward toward player approach / gap target
    Kind kind = VAULT;
    int poi_index = -1;
    int chest_index = -1;   // index into chest_spots (-1 if purely traversal/showcase)
};
```
Expose via GDExtension on `CityTerrainGenerator`:
- `Array get_challenge_anchors() const` returning `[{ "pos": Vector3, "approach": Vector3, "kind": StringName, "poi_index": int, "chest_index": int }]`.
- Extend `CityChestSpot` with `uint8_t lock_mode = 0;` (`0 = OPEN_AIR`, `1 = BURIED_MOUND`, `2 = ENCASED_VISIBLE`).

#### 5.4.2 Per-POI Challenge Budget & Six Distinct Set-Pieces *(User-decided 2A)*

All POIs keep their full relic quotas (`2` Island/Ruin, `3` Ship/Wall/Floating Island, `4` Spire), `VISIBLE_MIN_SPACING = 14.0 m`, and `4` guaranteed `Intake` relics (`>= 2` below `45 m`, `1` on Anchor Island):

1. **Sunken Islands (`ISLAND` — *Drop OR Carve*, plus Anchor Island Dawn 1 Showcase):**
   - **Budget (2 chests):** Standard Islands alternate deterministically (`poi.id % 2`) between **1 `CRANE` chest** OR **1 `SEA_CAVE` chest**, leaving the 2nd chest as an apex/open-air or buried-mound chest (preserving buried mounds for the PEAK `ChestLocator` and making individual Islands distinct!). The Dawn-1 **Anchor Island** gets **both** (`CRANE` + `SEA_CAVE`) plus the shoreline `SHOWCASE_BAY`!
   - **Rigged Timber Crane (`CRANE`):** Slender **`5.5 m`-tall `CITY_TIMBER` + `CITY_OVERGROWTH` stilt frame** (`0.55 m` leg thickness, `2.2 m` top platform) standing clear of walls so you cannot simply jump onto it. Burn the timber stilts (chest drops under gravity!), siphon them once charred/H2, bounce off the staged **Striped Rubber Bumper**, or ride a **Steam Geyser** from the waterline **Brazier**.
   - **Cliffside Sea-Cave Vein (`SEA_CAVE`, *DK Bananza*):** `3.6 × 3.2 × 3.6 m` hollow pocket carved into the island's rocky outer bluff (`carve = true`), front plugged with a visibly distinct **`CITY_SAND` / `CITY_RUBBLE` (H1) soft vein** leaving a `1.0 m` upper peep-gap showing the chest (`lock_mode = ENCASED_VISIBLE`). Carve straight in with the `1.5 m` dig bore or blast it open!
   - **Anchor Island Dawn-1 Showcase (`SHOWCASE_BAY`):** Facing the Starter Pier (`starter_pier_yaw`), stages a **Blazing Brazier** right at the water's edge, an angled **Striped Rubber Bumper**, and a **Red Fuel Drum** nestled against a cracked concrete block.

2. **Skyline Ruin Clusters (`RUIN_CLUSTER` — *Breach the Vault OR Skybridge Chasm*):**
   - **Budget (2 chests):** Alternates deterministically between **1 `VAULT` chest** OR **1 `CHASM` chest**, with the 2nd chest staying open-air or buried-mound.
   - **Sealed Masonry & Glass Vault (`VAULT`):** `4.0 × 3.5 × 4.0 m` hollow alcove carved into the base/mid-tier of the central monolith (`carve = true`), front sealed by a `1.2 m`-thick **`CITY_CONCRETE` / `CITY_BRICK` (H3) wall** topped by a `1.2 m`-tall **`CITY_GLASS` window band** showing the chest (`lock_mode = ENCASED_VISIBLE`). Crack via **Red Fuel Drum + Spark Box** blast, **Wet + Frost** (`Cryo Tank` + sea water), **Thermal Shock** on Glass, or **Intake 3**.
   - **Leaning-Tower Skybridge Chasm (`CHASM`):** High chest on the inward-leaning flanking tower across a `12–16 m` open gap from the central monolith, with an angled **Striped Rubber Bumper + Spark Box** staged on the launch lip.

3. **Smoldering Freighters (`SHIP` — *Boiler Steam Shaft + Hatched Cargo Hold*, 3 chests):**
   - **Boiler Steam Shaft (`STEAM_SHAFT`):** `Landmarks` anchors the blazing `Boiler` cleanly on deck with unobstructed vertical air directly beneath an overhanging mast/wheelhouse chest (`11–14 m` above deck). Splash Sea Water from your LIFO tip for an instant `14 m` **Steam Geyser** straight up!
   - **Hatched Midship Cargo Hold (`CARGO_HOLD`):** Caps one recessed midship hold (`h1` in `add_ship`) with a `1.0 m`-thick **`CITY_TIMBER` & `CITY_BROKEN_CONCRETE` hatch grate** (leaving a `1.0 m` center viewing gap showing the chest down inside, `lock_mode = ENCASED_VISIBLE`) right beside a **Red Fuel Drum & Oil Pool**—blast or burn open to drop into the hold!
   - 3rd chest remains spaced visible or buried deck cache.

4. **Fractured Seawalls (`WALL` — *Glacial Lock + Interior Wall Tunnel*, 3 chests):**
   - **Glacial Ice Monolith (`ICE_LOCK`):** One bastion/walkway chest physically **encased inside a `2.8 × 2.8 × 2.8 m` solid `CITY_ICE` block** (`lock_mode = ENCASED_VISIBLE`, locked until ice around its lid is melted with Fire, blasted with Oil, thermal-shocked, or carved with Intake 2).
   - **Interior Snow-Vein Wall Tunnel (`WALL_TUNNEL`, *DK Bananza*):** Behind one recessed arched **`CITY_GLASS` bay pane** (`add_wall`), embed a continuous stepped **`CITY_SNOW` / `CITY_RUBBLE` (H1) soft vein** (`2.6 m` wide) rising inside the wall thickness up to the mid-walkway / upper breach—shatter the glass and **carve your own sheltered interior tunnel** up through the sheer icy wall!
   - 2nd & 3rd chests sit on the bastion crown / buried snow cache.

5. **Storm-Suspended Floating Islands (`FLOATING_ISLAND` — *Skylight Drop + Sky-Chasm Launch*, 3 chests):**
   - **Sub-Deck Glass-Skylight Vault (`SKYLIGHT_VAULT`, *DK Bananza* Punch-Through):** `4.5 × 3.8 × 4.5 m` hollow chamber carved inside the upper rock belly right beneath the highway deck, capped by a `3.2 × 0.7 × 3.2 m` **`CITY_GLASS` floor skylight** with a chest resting `3.5 m` below (`lock_mode = ENCASED_VISIBLE`). Spot it under your feet, shatter the glass via blast / thermal shock / Intake 2, drop in, and bounce/climb out!
   - **Sky-Chasm Launch Lip (`CHASM`):** Stages an angled **Striped Rubber Bumper + Spark Box** on the approach edge for `16 m` **Charged Rubber** sky-chasm vaults alongside the summit chests.

6. **The Beacon Spire (`SPIRE` — *Electrified Cage & Magnetic Heist*, 4 chests):**
   - **Electrified Cage (`ELECTRIC_CAGE`):** On an upper collar deck (`crown_y` / collar ring), place an open-barred enclosure (`4.4 × 3.4 × 4.4 m`, **bars spaced `1.8 m` center-to-center** leaving `~1.3 m` clear gaps >> `0.76 m` chest clearance *(my call)*, plus a side **`CITY_GLASS` panel**). Build the cage's live-charged floor and bars from **wet conductive `CITY_CONCRETE` / `CITY_WEATHERED_STONE`** *(my call—electrically lethal while wet/charged, but non-magnetic so it never pins the chest against an exterior magnet!)* stamped continuously by a local `ToyProps`/cage charge emitter (`charge = 1.0, wetness = 0.8` + crackling blue arcs). Chest rests inside (`lock_mode = ENCASED_VISIBLE`) within `<= 6.5 m` of the exterior deck.
     - *4+ Solutions:* (1) Coat with staged **Rubber** (insulates *and* becomes a `16 m` Charged Rubber Catapult!), (2) **Magnetic Heist**: siphon/charge one of the staged loose **Steel** chunks outside the cage to **Magnet-yank the chest straight through the `1.3 m` bar gaps**, (3) Spray **Frost** from the staged **Cryo Tank** to freeze/break the wet electrical circuit (`frost > 0.5`), or (4) Shatter the side `CITY_GLASS` panel and vault onto a dry Foam block!
   - Remaining 3 chests fill spaced crown / buried slots.

#### 5.4.3 `Pickup`, `Pickups` & `Magnet` Updates (`pickup.gd`, `pickups.gd`, `magnet.gd`)
- **`lock_mode` on `Pickup` & `Pickups`:**
  - `OPEN_AIR` (`0`): standard visible chest + distant proxy.
  - `BURIED_MOUND` (`1`): standard buried chest (no distant proxy, locked until dug free).
  - `ENCASED_VISIBLE` (`2`): spawns a visible distant proxy (readable inside glass vaults, ice blocks, cages, and holds) AND runs `_update_covered()` lid-clearance checks identically to buried chests—so an `ICE_LOCK` chest stays locked and anchored while solid ice covers its lid, while chests sitting in open hollow rooms (`VAULT`, `SEA_CAVE`, `SKYLIGHT_VAULT`, `ELECTRIC_CAGE`) have clear air above their lid and unlock/accept `Magnet` pull immediately!
- **`Magnet` Priority Update (`magnet.gd`) *(my call)*:**
  - When a `Pickup` is within `REACH` (`9.0 m`) of both a player-built/fragment charged steel source and ambient world-generated static steel, prioritize the **loose fragment / player-built (`city.built`) charged steel** so player-created magnetic heists always win cleanly over background architecture.

---

## 6. What's Left to the Builder

- **Imported 3D Models & Authored Scene VFX for the 5 Toy Classes:** Copy `brazier_standing.glb`, `pressure_plate.glb`, `crystal_pillar.glb`, `dk_palette.png`, `dk_palette_emission.png`, `LICENSE.txt` (from `/home/jeremy/Pictures/slops/low poly/Dungeon_Kit`) and `barel.fbx`, `GasCan.fbx`, `6v Batteries by Jarlan Perez - 6lL1xaadlw0.glb` (renamed `6v_battery.glb`, from `/home/jeremy/Pictures/slops/low poly/barel`) into `game/world/toys/assets/`, normalize each model's imported scale/pivot so its base sits flush at `y = 0`, keep imported materials cel-safe (`roughness <= 0.85`, `specular_mode = SPECULAR_DISABLED`), and instance each model directly inside its editable `.tscn` scene (`blazing_brazier.tscn`, `fuel_drum_toy.tscn`, `rubber_bumper_toy.tscn`, `cryo_tank_toy.tscn`, `spark_box_toy.tscn`) with zero primitive `MeshInstance3D` stand-ins.
- **Exact SDF Carving & Lipschitz Bounds in `city_terrain.cpp`:** Tune local coordinates, `add_bound` / `bmin` / `bmax` padding, and solid-footing checks when carving `SEA_CAVE`, `VAULT`, `CARGO_HOLD`, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, and `ELECTRIC_CAGE` so hollow chambers never break adjacent cliffs or fail `selftest.cpp` invariants.
- **Fine-Tuning Sprayer Feel Constants:** Tune `BASE_SHOT_RADIUS` (`1.20–1.30 m`), `BASE_DIG_RADIUS` (`1.45–1.55 m`), `Tank.BASE_CAPACITY` (`72–88`), and cooldowns within narrow bands during hand playtesting so grounded building feels snappy while underfoot jump-pillaring remains naturally blocked.
- **Anchor Island Orientation Check:** Ensure `SHOWCASE_BAY` faces cleanly toward the Starter Pier (`starter_pier_yaw`) across seeds so Dawn 1 opens straight onto the readable chemistry trio.
- **Design Docs Sync:** Update `docs/design-docs/flooded_city_tower_gdd.md`, `docs/design-docs/elements-and-materials.md`, `docs/design-docs/archipelago-and-pois.md`, and `ENGINE_VERSIONS.md` to reflect the shipped LIFO tank, block/dig scale, local toy props, and 6 POI challenge structures.
